import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

void main() {
  const maxBytes = 10 * 1024 * 1024 ~/ 4 * 3;
  late MimoClient client;
  late List<http.Request> requests;
  late http.Response response;

  setUp(() {
    requests = [];
    response = http.Response.bytes(
        utf8.encode('{"choices":[{"message":{"content":"你好"}}]}'), 200);
    client = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: MockClient((request) async {
        requests.add(request);
        return response;
      }),
    );
  });
  tearDown(() => client.dispose());

  test('transcribes WAV and omits unset language', () async {
    expect(await client.transcribe(audio: [1, 2, 3]), '你好');
    expect(requests.single.url.path, '/v1/chat/completions');
    expect(requests.single.method, 'POST');
    expect(jsonDecode(requests.single.body), {
      'model': 'mimo-v2.5-asr',
      'messages': [
        {
          'role': 'user',
          'content': [
            {
              'type': 'input_audio',
              'input_audio': {'data': 'data:audio/wav;base64,AQID'},
            }
          ]
        }
      ]
    });
  });

  for (final language in AsrLanguage.values) {
    test('MP3 with explicit ${language.name} language', () async {
      await client.transcribe(
        audio: [255],
        format: AsrAudioFormat.mp3,
        language: language,
      );
      final body = jsonDecode(requests.single.body);
      expect(body['asr_options'], {'language': language.name});
      expect(body['messages'][0]['content'][0]['input_audio']['data'],
          'data:audio/mpeg;base64,/w==');
    });
  }

  test('allows exactly 10 MiB after base64', () async {
    expect(await client.transcribe(audio: Uint8List(maxBytes)), '你好');
  });

  test('rejects invalid bytes and oversize input before sending', () async {
    for (final bytes in <List<int>>[[], [-1], [256], Uint8List(maxBytes + 1)]) {
      await expectLater(client.transcribe(audio: bytes), throwsArgumentError);
    }
    expect(requests, isEmpty);
  });

  test('maps malformed ASR responses to SDK errors', () async {
    for (final raw in [
      'invalid',
      '{"choices":[]}',
      '{"choices":[{"message":{"content":42}}]}',
    ]) {
      response = http.Response(raw, 200);
      await expectLater(
          client.transcribe(audio: [1]), throwsA(isA<MimoException>()));
    }
  });

  test('keeps rate-limit metadata without echoing audio', () async {
    response = http.Response('AQID', 429, headers: {'retry-after': '3'});
    await expectLater(
        client.transcribe(audio: [1, 2, 3]),
        throwsA(isA<MimoRateLimitException>()
            .having((e) => e.retryAfter, 'retry', const Duration(seconds: 3))
            .having((e) => e.message, 'message', isNot(contains('AQID')))));
  });

  test('voice ID overrides enum and direction precedes text', () async {
    response = http.Response(
        '{"choices":[{"message":{"audio":{"data":"AQID"}}}]}', 200);
    await client.tts(
      input: 'Hi',
      voice: TtsVoice.defaultEn,
      voiceId: 'Mia',
      instructions: 'Quietly',
    );
    final body = jsonDecode(requests.single.body);
    expect(body['audio']['voice'], 'Mia');
    expect(body['messages'], [
      {'role': 'user', 'content': 'Quietly'},
      {'role': 'assistant', 'content': 'Hi'},
    ]);
  });

  test('rejects blank overrides before sending', () async {
    await expectLater(client.tts(input: 'Hi', voiceId: ' '), throwsArgumentError);
    await expectLater(
        client.tts(input: 'Hi', instructions: ''), throwsArgumentError);
    expect(requests, isEmpty);
  });
}
