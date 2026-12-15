import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mimo_flutter_sdk_community/src/client/client_config.dart';
import 'package:mimo_flutter_sdk_community/src/errors/mimo_exception.dart';
import 'package:mimo_flutter_sdk_community/src/models/common.dart';
import 'package:mimo_flutter_sdk_community/src/models/openai/openai_chunk.dart';
import 'package:mimo_flutter_sdk_community/src/models/openai/openai_request.dart';
import 'package:mimo_flutter_sdk_community/src/models/openai/openai_response.dart';
import 'package:mimo_flutter_sdk_community/src/services/openai_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../support/post_fixture.dart';

class MockClient extends Mock implements http.Client {}

class MockStreamedResponse extends Mock implements http.StreamedResponse {}

void main() {
  late MockClient mockClient;
  late OpenAIService service;

  const config = MimoClientConfig(
    apiKey: 'test-key',
    defaultFormat: MimoApiFormat.anthropic,
  );

  setUpAll(() {
    registerFallbackValue(Uri.parse('https://example.com'));
    registerFallbackValue(http.Request('POST', Uri.parse('https://example.com')));
  });

  setUp(() {
    mockClient = MockClient();
    forwardSendToPostFixture(mockClient);
    service = OpenAIService(config: config, client: mockClient);
  });

  final chatRequest = OpenAIChatRequest(
    model: 'mimo-v2-pro',
    messages: [OpenAIMessage.user('Hello')],
  );

  group('OpenAIService.chat', () {
    test('returns OpenAIChatResponse on success', () async {
      final responseBody = {
        'id': 'chatcmpl-1',
        'object': 'chat.completion',
        'created': 1234567890,
        'model': 'mimo-v2-pro',
        'choices': [
          {
            'index': 0,
            'message': {'role': 'assistant', 'content': 'Hi!'},
            'finish_reason': 'stop',
          }
        ],
        'usage': {
          'prompt_tokens': 5,
          'completion_tokens': 3,
          'total_tokens': 8,
        },
      };

      when(() => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer(
        (_) async => http.Response(jsonEncode(responseBody), 200),
      );

      final response = await service.chat(chatRequest);
      expect(response, isA<OpenAIChatResponse>());
      expect(response.id, 'chatcmpl-1');
      expect(response.choices, hasLength(1));

      verify(() => mockClient.post(
            Uri.parse('https://api.xiaomimimo.com/v1/chat/completions'),
            headers: config.buildHeaders(format: MimoApiFormat.openai),
            body: any(named: 'body'),
          )).called(1);
    });

    test('throws MimoAuthenticationException on 401', () async {
      when(() => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer(
        (_) async => http.Response(
          '{"error":{"message":"Invalid API key"}}',
          401,
        ),
      );

      expect(
        () => service.chat(chatRequest),
        throwsA(isA<MimoAuthenticationException>()),
      );
    });

    test('throws MimoRateLimitException on 429', () async {
      when(() => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer(
        (_) async => http.Response(
          '{"message":"Rate limited"}',
          429,
          headers: {'retry-after': '10'},
        ),
      );

      expect(
        () => service.chat(chatRequest),
        throwsA(isA<MimoRateLimitException>()),
      );
    });

    test('throws MimoServerException on 500', () async {
      when(() => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer(
        (_) async => http.Response('Internal Server Error', 500),
      );

      expect(
        () => service.chat(chatRequest),
        throwsA(isA<MimoServerException>()),
      );
    });

    test('throws MimoApiException on 400', () async {
      when(() => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer(
        (_) async => http.Response(
          '{"error":{"message":"Bad request"}}',
          400,
        ),
      );

      expect(
        () => service.chat(chatRequest),
        throwsA(isA<MimoApiException>()),
      );
    });

    test('throws MimoNetworkException on ClientException', () async {
      when(() => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenThrow(http.ClientException('Connection refused'));

      expect(
        () => service.chat(chatRequest),
        throwsA(isA<MimoNetworkException>()),
      );
    });

    test('sets stream=false in request body', () async {
      when(() => mockClient.post(
            any(),
            headers: any(named: 'headers'),
            body: any(named: 'body'),
          )).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'id': 'c1',
            'object': 'chat.completion',
            'created': 0,
            'model': 'm',
            'choices': [],
          }),
          200,
        ),
      );

      await service.chat(chatRequest);

      final captured =
          verify(() => mockClient.post(any(),
              headers: any(named: 'headers'),
              body: captureAny(named: 'body'))).captured.single as String;
      final body = jsonDecode(captured) as Map<String, dynamic>;
      expect(body['stream'], false);
    });
  });

  group('OpenAIService.chatStream', () {
    test('yields OpenAIChunk events on success', () async {
      const sseData = 'data: {"id":"c1","object":"chat.completion.chunk","created":0,"model":"m","choices":[{"index":0,"delta":{"content":"Hi"},"finish_reason":null}]}\n\ndata: [DONE]\n\n';
      final bytes = Stream<List<int>>.fromIterable([utf8.encode(sseData)]);

      when(() => mockClient.send(any())).thenAnswer(
        (_) async => http.StreamedResponse(bytes, 200),
      );

      final chunks = await service.chatStream(chatRequest).toList();
      expect(chunks, hasLength(1));
      expect(chunks[0], isA<OpenAIChunk>());
      expect(chunks[0].id, 'c1');
      final sent = verify(() => mockClient.send(captureAny())).captured.single
          as http.Request;
      expect(sent.headers['api-key'], 'test-key');
      expect(sent.headers.containsKey('x-api-key'), isFalse);
    });

    test('throws on non-200 status', () async {
      final bytes = Stream<List<int>>.fromIterable([utf8.encode('Unauthorized')]);

      when(() => mockClient.send(any())).thenAnswer(
        (_) async => http.StreamedResponse(bytes, 401),
      );

      expect(
        () => service.chatStream(chatRequest).toList(),
        throwsA(isA<MimoAuthenticationException>()),
      );
    });

    test('throws MimoNetworkException on ClientException', () async {
      when(() => mockClient.send(any()))
          .thenThrow(http.ClientException('Network error'));

      expect(
        () => service.chatStream(chatRequest).toList(),
        throwsA(isA<MimoNetworkException>()),
      );
    });
  });

  group('OpenAIService.tts', () {
    const model = 'mimo-v2.5-tts';

    void respond(String body, [int status = 200]) {
      when(() => mockClient.post(any(),
              headers: any(named: 'headers'), body: any(named: 'body')))
          .thenAnswer((_) async => http.Response(body, status));
    }

    test('posts assistant text and decodes chat audio', () async {
      respond('{"choices":[{"message":{"audio":{"data":"AQIDBAU="}}}]}');
      final result = await service.tts(
        model: model,
        input: '你好',
        voice: 'default_zh',
        format: 'pcm16',
      );
      expect(result, [1, 2, 3, 4, 5]);
      final captured = verify(() => mockClient.post(
            Uri.parse('https://api.xiaomimimo.com/v1/chat/completions'),
            headers: config.buildHeaders(format: MimoApiFormat.openai),
            body: captureAny(named: 'body'),
          )).captured.single as String;
      expect(jsonDecode(captured), {
        'model': model,
        'messages': [
          {'role': 'assistant', 'content': '你好'},
        ],
        'audio': {'format': 'pcm16', 'voice': 'default_zh'},
      });
    });

    for (final body in [
      'invalid JSON',
      '{"choices":[]}',
      '{"choices":[{"message":{}}]}',
      '{"choices":[{"message":{"audio":{"data":42}}}]}',
      '{"choices":[{"message":{"audio":{"data":""}}}]}',
      '{"choices":[{"message":{"audio":{"data":"!!"}}}]}',
    ]) {
      test('rejects invalid audio response $body', () async {
        respond(body);
        await expectLater(service.tts(model: model, input: 'Hi'),
            throwsA(isA<MimoException>()));
      });
    }

    test('maps API errors', () async {
      respond('Bad request', 400);
      await expectLater(service.tts(model: model, input: 'Hi'),
          throwsA(isA<MimoApiException>()));
    });

    test('maps network errors', () async {
      when(() => mockClient.post(any(),
              headers: any(named: 'headers'), body: any(named: 'body')))
          .thenThrow(http.ClientException('offline'));
      await expectLater(service.tts(model: model, input: 'Hi'),
          throwsA(isA<MimoNetworkException>()));
    });
  });
}
