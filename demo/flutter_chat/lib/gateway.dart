import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'media.dart';

enum Mode { offline, live }

class Turn {
  const Turn(this.prompt, this.reply, {this.withImage = false});

  final String prompt;
  final String reply;
  final bool withImage;
}

const maxTurns = 10;
const messageLimit = 4096;
const speechLimit = 1000;

/// One operation owns one client, including its optional health preflight.
class Gateway {
  Gateway(this._client);

  final http.Client _client;
  final _abort = Completer<void>();

  void close() {
    if (_abort.isCompleted) return;
    _abort.complete();
    _client.close();
  }

  Future<http.ByteStream> _request(
    String path,
    String expected, {
    Uint8List? body,
    String type = 'application/json',
  }) async {
    if (_abort.isCompleted) throw StateError('Closed');
    final request = http.AbortableRequest(
      body == null ? 'GET' : 'POST',
      Uri.http('127.0.0.1:8787', path),
      abortTrigger: _abort.future,
    )..followRedirects = false;
    if (body != null) {
      request.headers['content-type'] = type;
      request.bodyBytes = body;
    }
    final response = await _client.send(request);
    if (response.statusCode != 200 ||
        response.headers['content-type']?.split(';').first.trim() != expected) {
      await response.stream.listen(null).cancel();
      throw const FormatException();
    }
    return response.stream;
  }

  Future<Mode> health() async {
    final stream = await _request('/health', 'application/json');
    return switch (jsonDecode(await stream.bytesToString())) {
      {'mode': 'offline'} => Mode.offline,
      {'mode': 'live'} => Mode.live,
      _ => throw const FormatException(),
    };
  }

  Stream<String> chat(
    List<Turn> history,
    String prompt,
    MediaFile? image,
  ) async* {
    if (prompt.trim().isEmpty ||
        prompt.length > messageLimit ||
        (image != null && !image.isImage)) {
      throw const FormatException();
    }
    final body = utf8.encode(
      jsonEncode({
        'messages': [
          for (final turn
              in history.reversed.take(maxTurns).toList().reversed) ...[
            {'role': 'user', 'content': turn.prompt},
            {'role': 'assistant', 'content': turn.reply},
          ],
          {'role': 'user', 'content': prompt},
        ],
        if (image != null)
          'image': {'mimeType': image.type, 'data': base64Encode(image.bytes)},
      }),
    );
    if (body.length > 2 * mib) throw const FormatException();
    final stream = await _request('/chat', 'application/x-ndjson', body: body);
    var done = false;
    var nonblank = false;
    var length = 0;
    // Forward cancellation to the byte stream even if no delta has arrived.
    yield* stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .transform(
          StreamTransformer<String, String>.fromHandlers(
            handleData: (line, sink) {
              final item = jsonDecode(line);
              if (done || item is! Map || item.length != 1) {
                throw const FormatException();
              }
              switch (item) {
                case {'delta': String text}:
                  length += text.length;
                  if (length > messageLimit) throw const FormatException();
                  nonblank |= text.trim().isNotEmpty;
                  sink.add(text);
                case {'done': true} when nonblank:
                  done = true;
                default:
                  throw const FormatException();
              }
            },
            handleDone: (sink) {
              if (!done) sink.addError(const FormatException());
              sink.close();
            },
          ),
        );
  }

  Future<String> transcribe(MediaFile file) async {
    if (file.isImage) throw const FormatException();
    final response = await _request(
      '/transcribe',
      'application/json',
      body: file.bytes,
      type: file.type,
    );
    if (jsonDecode(await response.bytesToString()) case {
      'text': String text,
    } when text.trim().isNotEmpty) {
      return text;
    }
    throw const FormatException();
  }

  Future<Uint8List> speech(String text) async {
    if (text.trim().isEmpty || text.length > speechLimit) {
      throw const FormatException();
    }
    final response = await _request(
      '/speech',
      'audio/wav',
      body: utf8.encode(jsonEncode({'text': text})),
    );
    return response.toBytes();
  }
}
