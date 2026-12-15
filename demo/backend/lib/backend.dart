import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'input.dart';
import 'offline.dart';

const _failure = 'Upstream request failed';
const _origins = {'http://localhost:7357', 'http://127.0.0.1:7357'};
const _routes = {
  '/health': 'GET',
  '/chat': 'POST',
  '/transcribe': 'POST',
  '/speech': 'POST',
};

class Backend {
  Backend._(this._server, this._client) {
    _server.listen(_handle);
  }

  final HttpServer _server;
  final MimoClient? _client;
  final _streams = <Socket, StreamIterator<String>>{};

  Uri get url => Uri.http('127.0.0.1:${_server.port}');

  static Future<Backend> start({
    int port = 8787,
    bool live = false,
    String? apiKey,
    MimoClient Function(String) createClient = MimoClient.withApiKey,
  }) async {
    final key = apiKey?.trim() ?? '';
    if (live && key.isEmpty) throw ArgumentError('Missing MIMO_API_KEY');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    try {
      return Backend._(server, live ? createClient(key) : null);
    } catch (_) {
      await server.close(force: true);
      rethrow;
    }
  }

  Future<void> close() async {
    try {
      await _server.close(force: true);
      for (final entry in _streams.entries.toList()) {
        _streams.remove(entry.key);
        entry.key.destroy();
        await entry.value.cancel();
      }
    } finally {
      _client?.dispose();
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    response.done.ignore();
    Stream<String>? chat;
    try {
      chat = await _route(request);
    } on BadRequest catch (e) {
      _json(response, {'error': 'Request rejected'}, e.status);
    } catch (_) {
      _json(response, {'error': _failure}, 502);
    }
    // After detaching, a disconnected peer cannot receive an HTTP error.
    try {
      if (chat != null) {
        await _stream(response, chat);
      } else {
        await response.close();
      }
    } on IOException {
      return;
    }
  }

  String _validate(HttpRequest request) {
    final response = request.response;
    final uri = request.uri;
    if (uri.hasScheme || uri.hasAuthority || uri.hasQuery || uri.hasFragment) {
      throw const BadRequest();
    }
    final method = _routes[uri.path];
    if (method == null) throw const BadRequest(404);
    final headers = request.headers;
    final host = _single(headers, 'host');
    final origin = _single(headers, 'origin');
    if ((host != url.authority && host != 'localhost:${_server.port}') ||
        (origin != null && !_origins.contains(origin)) ||
        headers['authorization'] != null ||
        headers['api-key'] != null ||
        headers['x-api-key'] != null ||
        headers['proxy-authorization'] != null) {
      throw const BadRequest(403);
    }
    response.headers.set('Vary', 'Origin');
    if (request.method == 'OPTIONS') {
      final requested = _single(headers, 'access-control-request-headers');
      if (origin == null ||
          _single(headers, 'access-control-request-method') != method ||
          (requested != null && requested.toLowerCase() != 'content-type')) {
        throw const BadRequest(403);
      }
      response.headers
        ..set('Access-Control-Allow-Methods', method)
        ..set('Access-Control-Allow-Headers', 'Content-Type');
    }
    if (origin != null) {
      response.headers.set('Access-Control-Allow-Origin', origin);
    }
    if (request.method == 'OPTIONS' || request.method == 'GET') {
      if (request.contentLength > 0 || headers.chunkedTransferEncoding) {
        throw const BadRequest();
      }
      if (request.method == 'OPTIONS') {
        response.statusCode = 204;
        return '';
      }
    }
    if (request.method != method) {
      response.headers.set('Allow', '$method, OPTIONS');
      throw const BadRequest(405);
    }

    final type = _single(headers, 'content-type')?.toLowerCase() ?? '';
    if (headers['content-encoding'] != null) throw const BadRequest(415);
    if ((uri.path == '/chat' || uri.path == '/speech') &&
        !RegExp(r'^application/json(;\s*charset=(utf-8|"utf-8"))?$')
            .hasMatch(type)) {
      throw const BadRequest(415);
    }
    return type;
  }

  Future<Stream<String>?> _route(HttpRequest request) async {
    final type = _validate(request);
    if (request.method == 'OPTIONS') return null;
    final response = request.response;
    final client = _client;
    switch (request.uri.path) {
      case '/health':
        _json(response, {'mode': client == null ? 'offline' : 'live'});
      case '/chat':
        final body = await readJson(request, 2 * mib);
        final messages = chatMessages(body);
        if (client == null) return demoChat(body['image']?['mimeType']);
        return _chatDeltas(client.chatStream(OpenAIChatRequest(
          model: MimoModel.mimoV26Flash.id,
          messages: messages,
        )));
      case '/transcribe':
        final format = switch (type) {
          'audio/wav' => AsrAudioFormat.wav,
          'audio/mpeg' => AsrAudioFormat.mp3,
          _ => throw const BadRequest(415),
        };
        final audio = await readBody(request, 5 * mib);
        final text = client == null
            ? 'Offline demo · Hello from the recording.'
            : await client.transcribe(audio: audio, format: format);
        _json(response, {'text': text});
      case '/speech':
        final body = await readJson(request, 8192);
        if (body.length != 1) throw const BadRequest();
        final text = textField(body['text'], 1000);
        final wav = client == null ? demoWav() : await client.tts(input: text);
        if (wav.length <= 44 ||
            String.fromCharCodes(wav, 0, 4) != 'RIFF' ||
            String.fromCharCodes(wav, 8, 12) != 'WAVE') {
          throw const FormatException();
        }
        response.headers.contentType = ContentType('audio', 'wav');
        response.add(wav);
    }
    return null;
  }

  // Listen for EOF even when the SDK is idle. Use a close-delimited HTTP
  // response so each flushed line can go directly to the detached socket.
  Future<void> _stream(HttpResponse response, Stream<String> deltas) async {
    response.persistentConnection = false;
    response.headers
      ..chunkedTransferEncoding = false
      ..contentType = ContentType('application', 'x-ndjson', charset: 'utf-8');
    final socket = await response.detachSocket();
    socket.done.ignore();
    final iterator = StreamIterator(deltas);
    _streams[socket] = iterator;
    void cancel() {
      _streams.remove(socket);
      iterator.cancel().ignore();
    }

    final peer = socket.listen(null,
        onDone: cancel, onError: (_) => cancel(), cancelOnError: true);
    Future<void> send(Map<String, Object> line) async {
      socket.add(utf8.encode('${jsonEncode(line)}\n'));
      await socket.flush();
    }

    try {
      try {
        while (await iterator.moveNext()) {
          await send({'delta': iterator.current});
        }
        if (_streams.containsKey(socket)) await send({'done': true});
      } catch (_) {
        if (_streams.containsKey(socket)) await send({'error': _failure});
      }
      await socket.close();
    } finally {
      _streams.remove(socket);
      socket.destroy();
      await peer.cancel();
      await iterator.cancel();
    }
  }
}

// Keep cancellation connected to the SDK even while no chunks are arriving.
// EOF (including [DONE]) alone does not establish a complete answer.
Stream<String> _chatDeltas(Stream<OpenAIChunk> chunks) {
  var hasText = false;
  var stopped = false;
  return chunks.transform(StreamTransformer<OpenAIChunk, String>.fromHandlers(
    handleData: (chunk, sink) {
      for (final choice in chunk.choices) {
        if (choice.index != 0) continue;
        final reason = choice.finishReason;
        if (stopped || (reason != null && reason != 'stop')) {
          sink.addError(const FormatException());
          return;
        }
        stopped = reason == 'stop';
        final text = choice.delta.content;
        if (text != null && text.isNotEmpty) {
          hasText = hasText || text.trim().isNotEmpty;
          sink.add(text);
        }
      }
    },
    handleDone: (sink) {
      if (!hasText || !stopped) sink.addError(const FormatException());
      sink.close();
    },
  ));
}

String? _single(HttpHeaders headers, String name) {
  final values = headers[name];
  if (values == null) return null;
  if (values.length != 1) throw const BadRequest(403);
  return values.single;
}

void _json(HttpResponse response, Map<String, String> value,
    [int status = 200]) {
  response.statusCode = status;
  response.headers.contentType = ContentType.json;
  response.add(utf8.encode(jsonEncode(value)));
}
