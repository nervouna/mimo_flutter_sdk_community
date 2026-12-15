import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:http/testing.dart';
import 'package:mimo_demo_backend/backend.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

const user = {'role': 'user', 'content': 'Hello'};
const assistant = {'role': 'assistant', 'content': 'Hi'};
const chat = {
  'messages': [user]
};
const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=';
const image = {'mimeType': 'image/png', 'data': png};
const origin = 'http://localhost:7357';

String event(String text, {int index = 0, String? finish}) =>
    'data: ${jsonEncode({
          'id': 'fixture',
          'model': 'fixture',
          'created': 0,
          'object': 'chat.completion.chunk',
          'choices': [
            {
              'index': index,
              'delta': {if (text.isNotEmpty) 'content': text},
              if (finish != null) 'finish_reason': finish,
            }
          ]
        })}\n\n';

void checkWav(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
  expect(data.getUint32(4, Endian.little), bytes.length - 8);
  expect(ascii.decode(bytes.sublist(8, 16)), 'WAVEfmt ');
  expect(data.getUint16(20, Endian.little), 1);
  expect(ascii.decode(bytes.sublist(36, 40)), 'data');
  expect(data.getUint32(40, Endian.little), bytes.length - 44);
  expect(bytes.skip(44).any((b) => b != 0), isTrue);
}

void main() {
  late Uri base;
  late http.Client local;

  setUp(() {
    local = IOClient(HttpClient()..findProxy = (_) => 'DIRECT');
    addTearDown(local.close);
  });

  Future<void> start([http.Client? transport]) async {
    final backend = await Backend.start(
      port: 0,
      live: transport != null,
      apiKey: 'fixture',
      createClient: (key) => MimoClient(
        config: MimoClientConfig(apiKey: key),
        httpClient: transport ?? (throw StateError('Unexpected SDK use')),
      ),
    );
    addTearDown(backend.close);
    base = backend.url;
    expect(base.host, '127.0.0.1');
  }

  Future<http.Response> post(String path, Object body,
          {String type = 'application/json',
          Map<String, String> headers = const {}}) =>
      local.post(base.resolve(path),
          headers: {'content-type': type, ...headers},
          body: body is List<int> ? body : utf8.encode(jsonEncode(body)));

  List<dynamic> records(http.Response response) {
    expect(response.statusCode, 200);
    expect(response.headers['content-type'], contains('application/x-ndjson'));
    expect(response.body, endsWith('\n'));
    return const LineSplitter().convert(response.body).map(jsonDecode).toList();
  }

  test('CLI --port=0 prints a usable loopback URL', () async {
    final process = await Process.start(
        Platform.resolvedExecutable, ['bin/server.dart', '--port=0'],
        includeParentEnvironment: false);
    try {
      final line = await process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 10));
      expect(line, matches(r'^http://127\.0\.0\.1:[1-9][0-9]*$'));
      final health = await local.get(Uri.parse(line).resolve('/health'));
      expect(jsonDecode(health.body), {'mode': 'offline'});
    } finally {
      process.kill();
      await process.exitCode.timeout(const Duration(seconds: 3), onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return process.exitCode;
      });
    }
  });

  test('live startup requires a nonblank server key', () async {
    for (final key in [null, '  ']) {
      await expectLater(
          Backend.start(port: 0, live: true, apiKey: key), throwsArgumentError);
    }
  });

  group('offline even with a key', () {
    setUp(() => start());

    test('health, streaming chat, image, playable WAV and transcription',
        () async {
      final health = await local.get(base.resolve('/health'),
          headers: {'host': 'localhost:${base.port}'});
      expect(jsonDecode(health.body), {'mode': 'offline'});
      expect(health.headers, isNot(contains('access-control-allow-origin')));
      for (final withImage in [false, true]) {
        final parts = records(
            await post('/chat', {...chat, if (withImage) 'image': image}));
        expect(parts.removeLast(), {'done': true});
        expect(parts.length, greaterThan(1));
        final text = parts.map((p) => p['delta'] as String).join();
        expect(text, contains('Offline demo'));
        if (withImage) expect(text, contains('PNG'));
      }
      final speech = await post('/speech', {'text': 'Hi'});
      expect(speech.headers['content-type'], 'audio/wav');
      checkWav(speech.bodyBytes);
      final asr =
          await post('/transcribe', speech.bodyBytes, type: 'audio/wav');
      expect(jsonDecode(asr.body)['text'], contains('Offline demo'));
    });

    test('restricts host, origin, routes, methods and preflight headers',
        () async {
      for (final value in [origin, 'http://127.0.0.1:7357']) {
        final headers = {'origin': value};
        final response = await post('/chat', chat, headers: headers);
        expect(response.headers['access-control-allow-origin'], value);
        final preflight = http.Request('OPTIONS', base.resolve('/chat'));
        preflight.headers.addAll({
          ...headers,
          'access-control-request-method': 'POST',
          'access-control-request-headers': 'Content-Type'
        });
        final result =
            await http.Response.fromStream(await local.send(preflight));
        expect(result.statusCode, 204);
        expect(result.headers['access-control-allow-methods'], 'POST');
        expect(result.headers['access-control-allow-headers'], 'Content-Type');
      }
      for (final headers in [
        {'host': 'example.invalid:${base.port}'},
        {'host': 'localhost:1'},
        {'host': '127.0.0.1:${base.port}@example.invalid'},
        {'origin': 'null'},
        {'origin': 'http://localhost:7358'},
        {'origin': 'http://127.0.0.1:7357.invalid'},
        {'origin': '$origin, http://example.invalid'},
        {'authorization': 'unexpected'},
        {'api-key': 'unexpected'},
      ]) {
        final res = await post('/chat', chat, headers: headers);
        expect(res.statusCode, 403, reason: headers.keys.single);
        expect(res.headers, isNot(contains('access-control-allow-origin')));
      }
      for (final header in [
        {'access-control-request-method': 'DELETE'},
        {
          'access-control-request-method': 'POST',
          'access-control-request-headers': 'authorization'
        },
      ]) {
        final req = http.Request('OPTIONS', base.resolve('/chat'));
        req.headers.addAll({'origin': origin, ...header});
        expect(
            (await http.Response.fromStream(await local.send(req))).statusCode,
            403);
      }
      expect((await local.get(base.resolve('/chat'))).statusCode, 405);
      expect((await post('/health', chat)).statusCode, 405);
      expect((await post('/other', chat)).statusCode, 404);
      expect((await post('/chat?url=https://example.invalid', chat)).statusCode,
          400);
    });

    test('rejects unsupported media, malformed JSON and invalid inputs',
        () async {
      expect((await post('/chat', chat, type: 'text/plain')).statusCode, 415);
      expect(
          (await post('/speech', {}, type: 'application/json; charset=latin1'))
              .statusCode,
          415);
      expect(
          (await post('/transcribe', [1], type: 'audio/ogg')).statusCode, 415);
      expect((await post('/transcribe', <int>[], type: 'audio/wav')).statusCode,
          400);
      expect((await post('/speech', {'text': ' '})).statusCode, 400);
      for (final invalid in <Object>[
        [255],
        [123],
        {},
        {'messages': []},
        {
          'messages': [assistant]
        },
        {
          'messages': [user, user]
        },
        {
          'messages': [user, assistant]
        },
        {
          'messages': [
            {'role': 'system', 'content': 'Hi'}
          ]
        },
        {
          'messages': [
            {...user, 'content': 1}
          ]
        },
        {
          'messages': [
            {...user, 'content': '  '}
          ]
        },
        {
          'messages': [
            {...user, 'url': 'https://example.invalid'}
          ]
        },
        for (final field in [
          'model',
          'apiKey',
          'baseUrl',
          'instructions',
          'url'
        ])
          {...chat, field: 'https://example.invalid'},
        for (final bad in [
          null,
          {'url': 'https://example.invalid'},
          {...image, 'mimeType': 'image/gif'},
          {...image, 'mimeType': 'image/jpeg'},
          {...image, 'data': '###'},
          {...image, 'data': 'AQID'}
        ])
          {...chat, 'image': bad},
      ]) {
        expect((await post('/chat', invalid)).statusCode, 400);
      }
    });

    test('bounds history, text, image and declared or chunked body sizes',
        () async {
      for (final input in [
        {'messages': List.generate(23, (i) => i.isEven ? user : assistant)},
        {
          'messages': [
            {...user, 'content': 'x' * 4097}
          ]
        },
        {
          ...chat,
          'image': {...image, 'data': base64Encode(Uint8List(1024 * 1024 + 1))}
        },
      ]) {
        expect((await post('/chat', input)).statusCode, 413);
      }
      expect((await post('/speech', {'text': 'x' * 1001})).statusCode, 413);
      expect(
          (await post('/transcribe', Uint8List(5 * 1024 * 1024 + 1),
                  type: 'audio/mpeg'))
              .statusCode,
          413);
      final req = http.StreamedRequest('POST', base.resolve('/speech'));
      req.headers['content-type'] = 'application/json';
      final reply = local.send(req);
      req.sink
        ..add(Uint8List(8192))
        ..add([1]);
      await req.sink.close();
      expect((await http.Response.fromStream(await reply)).statusCode, 413);
    });
  });

  test('live maps only validated history, image and audio to the SDK',
      () async {
    await start();
    final wav = (await post('/speech', {'text': 'Fixture'})).bodyBytes;
    final requests = <http.Request>[];
    await start(MockClient((req) async {
      requests.add(req);
      final body = jsonDecode(req.body);
      if (body['stream'] == true) {
        final stream =
            "${event('你好')}${event('', finish: 'stop')}data: [DONE]\n\n";
        return http.Response.bytes(utf8.encode(stream), 200);
      }
      final message = body.containsKey('audio')
          ? {
              'audio': {'data': base64Encode(wav)}
            }
          : {'content': 'hello'};
      return http.Response(
          jsonEncode({
            'choices': [
              {'message': message}
            ]
          }),
          200);
    }));
    expect(jsonDecode((await local.get(base.resolve('/health'))).body),
        {'mode': 'live'});
    expect(
        (await post('/chat', {...chat, 'url': 'https://example.invalid'}))
            .statusCode,
        400);
    final reply = await post('/chat', {
      'messages': [user, assistant, user],
      'image': image,
    }, headers: {
      'x-unrelated': 'ignore'
    });
    expect(records(reply), [
      {'delta': '你好'},
      {'done': true}
    ]);
    final body = jsonDecode(requests.single.body);
    expect(body['model'], MimoModel.mimoV26Flash.id);
    expect(body['messages'], [
      user,
      assistant,
      {
        'role': 'user',
        'content': [
          {'type': 'text', 'text': 'Hello'},
          {
            'type': 'image_url',
            'image_url': {'url': 'data:image/png;base64,$png'}
          }
        ]
      }
    ]);
    for (final type in ['audio/wav', 'audio/mpeg']) {
      final asr = await post('/transcribe', [1, 2, 3], type: type);
      expect(jsonDecode(asr.body), {'text': 'hello'});
      final request = jsonDecode(requests.last.body);
      expect(request['model'], MimoModel.mimoV25Asr.id);
      expect(request['messages'][0]['content'][0]['input_audio']['data'],
          'data:$type;base64,AQID');
    }
    final speech = await post('/speech', {'text': 'Hello'});
    expect(speech.bodyBytes, wav);
    final tts = jsonDecode(requests.last.body);
    expect(tts['audio']['format'], 'wav');
    expect(tts['messages'], [
      {'role': 'assistant', 'content': 'Hello'}
    ]);
    for (final req in requests) {
      expect(
          req.url.toString(), 'https://api.xiaomimimo.com/v1/chat/completions');
      expect(req.headers, isNot(contains('x-unrelated')));
    }
  });

  for (final ending in {
    'EOF': '',
    'DONE without stop': 'data: [DONE]\n\n',
    'stop on another choice': event('', index: 1, finish: 'stop'),
    'length limit': event('', finish: 'length'),
    'filtered reply': event('', finish: 'content_filter'),
  }.entries) {
    test('partial text followed by ${ending.key} ends in an error', () async {
      await start(MockClient(
          (_) async => http.Response(event('partial') + ending.value, 200)));
      expect(records(await post('/chat', chat)), [
        {'delta': 'partial'},
        {'error': 'Upstream request failed'}
      ]);
    });
  }

  for (final text in ['', '  ']) {
    test('stop with ${text.isEmpty ? 'empty' : 'blank'} text fails', () async {
      await start(MockClient((_) async => http.Response(
          event('other', index: 1) + event(text, finish: 'stop'), 200)));
      expect(records(await post('/chat', chat)), [
        if (text.isNotEmpty) {'delta': text},
        {'error': 'Upstream request failed'}
      ]);
    });
  }

  test('redacts failures before SDK headers and during streaming', () async {
    await start(MockClient((_) async => throw http.ClientException('private')));
    expect(records(await post('/chat', chat)), [
      {'error': 'Upstream request failed'}
    ]);
    final failure = await post('/speech', {'text': 'Hello'});
    expect(failure.statusCode, 502);
    expect(jsonDecode(failure.body), {'error': 'Upstream request failed'});
    await start(MockClient((_) async => http.Response(
        '{"choices":[{"message":{"audio":{"data":"AQID"}}}]}', 200)));
    expect((await post('/speech', {'text': 'Hello'})).statusCode, 502);
    await start(MockClient(
        (_) async => http.Response('${event('first')}data: private\n\n', 200)));
    expect(records(await post('/chat', chat)), [
      {'delta': 'first'},
      {'error': 'Upstream request failed'}
    ]);
  });

  test('flushes before upstream ends and cancels idle SDK stream on disconnect',
      () async {
    final cancelled = Completer<void>();
    final source = StreamController<List<int>>(onCancel: cancelled.complete);
    addTearDown(source.close);
    source.add(utf8.encode(event('first')));
    await start(MockClient.streaming((_, body) async {
      await body.drain<void>();
      return http.StreamedResponse(source.stream, 200);
    }));
    final request = http.Request('POST', base.resolve('/chat'))
      ..headers['content-type'] = 'application/json'
      ..body = jsonEncode(chat);
    const timeout = Duration(seconds: 5);
    final response = await local.send(request).timeout(timeout);
    final line = await response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(timeout);
    expect(jsonDecode(line), {'delta': 'first'});
    local.close();
    await cancelled.future.timeout(timeout);
  });
}
