import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

MimoClient _client(Stream<List<int>> bytes,
    {int status = 200, Map<String, String> headers = const {}}) {
  final client = MimoClient(
    config: const MimoClientConfig(apiKey: 'test'),
    httpClient: MockClient.streaming(
        (_, __) async => http.StreamedResponse(bytes, status, headers: headers)),
  );
  addTearDown(client.dispose);
  return client;
}

MimoClient _reply(String body) => _client(Stream.value(utf8.encode(body)));

void main() {
  const chat = OpenAIChatRequest(model: 'm', messages: []);
  const messages =
      AnthropicMessagesRequest(model: 'm', maxTokens: 8, messages: []);
  final responses = ResponsesRequest(model: 'm', input: 'hello');
  const completion =
      '"id":"c","object":"chat.completion","created":0,"model":"m"';
  const message = '"id":"a","type":"message","role":"assistant","model":"m"';
  const result = '"id":"r","status":"completed"';
  const error = '{"error":{"message":"private"}}';
  final invalid = isA<MimoInvalidResponseException>()
      .having((e) => e.message, 'message', isNot(contains('private')));
  final failure = isA<MimoApiException>()
      .having((e) => e.statusCode, 'statusCode', 200)
      .having((e) => e.message, 'message', isNot(contains('private')));

  void protocol(
    String name,
    Future<Object> Function(MimoClient) request,
    Stream<Object> Function(MimoClient) stream, {
    required List<String> badReplies,
    required List<String> badEvents,
    required String errorFrame,
    required String validFrame,
    required Matcher expected,
  }) {
    group(name, () {
      test('rejects malformed UTF-8, JSON and non-object roots', () async {
        for (final bytes in [
          [255],
          utf8.encode('private{'),
          utf8.encode('[]'),
        ]) {
          await expectLater(
              request(_client(Stream.value(bytes))), throwsA(invalid));
          final frame = [...utf8.encode('data: '), ...bytes, 10, 10];
          await expectLater(
              stream(_client(Stream.value(frame))).toList(), throwsA(invalid));
        }
      });

      test('rejects wrong nested types and missing required data', () async {
        for (final body in badReplies) {
          await expectLater(request(_reply(body)), throwsA(invalid));
        }
        for (final body in badEvents) {
          await expectLater(
              stream(_reply('data: $body\n\n')).toList(), throwsA(invalid));
        }
      });

      test('reports provider failures in successful JSON and SSE', () async {
        await expectLater(request(_reply(error)), throwsA(failure));
        for (final frame in ['data: $error', errorFrame]) {
          await expectLater(
              stream(_reply('$frame\n\n')).toList(), throwsA(failure));
        }
      });

      test('delivers split UTF-8 before EOF and propagates cancellation',
          () async {
        final source = StreamController<List<int>>();
        addTearDown(source.close);
        for (final byte in utf8.encode('data: $validFrame\n\n')) {
          source.add([byte]);
        }
        expect(await stream(_client(source.stream)).first, expected);
        expect(source.hasListener, isFalse);
      });

      test('preserves timeouts, network failures and application errors',
          () async {
        for (final error in [
          TimeoutException('idle'),
          http.ClientException('offline'),
          const MimoApiException('upstream', statusCode: 403),
          const FormatException('application'),
        ]) {
          final matcher =
              error is TimeoutException || error is http.ClientException
                  ? isA<MimoNetworkException>()
                  : same(error);
          await expectLater(
              request(_client(Stream.error(error))), throwsA(matcher));
          await expectLater(
              stream(_client(Stream.error(error))).toList(), throwsA(matcher));
        }
      });
    });
  }

  protocol(
    'chat',
    (sdk) => sdk.chat(chat),
    (sdk) => sdk.chatStream(chat),
    badReplies: [
      '{$completion,"choices":[{"index":0,"message":{"role":1}}]}',
      '{$completion,"choices":[{"index":0,"message":{"role":"assistant","content":42}}]}',
      '{$completion,"choices":[{"index":0,"message":{"role":"assistant",'
          '"content":[{"type":"image_url","image_url":{"url":"data:private"}}]}}]}',
      '{$completion}',
    ],
    badEvents: [
      '{$completion,"choices":[{"index":0,"delta":{"content":false}}]}',
      '{$completion,"choices":null}',
    ],
    errorFrame: 'event: error\ndata: {"message":"private"}',
    validFrame: '{$completion,"choices":[{"index":0,"delta":{"content":"你"}}],'
        '"extra":true}',
    expected: isA<OpenAIChunk>()
        .having((c) => c.choices.single.delta.content, 'content', '你'),
  );

  protocol(
    'messages',
    (sdk) => sdk.messages(messages),
    (sdk) => sdk.messagesStream(messages),
    badReplies: [
      '{$message,"content":[42]}',
      '{$message,"content":[],"usage":{"output_tokens":"private"}}',
      '{$message}',
    ],
    badEvents: [
      '{"type":"message_delta","delta":{"stop_reason":42}}',
      '{"type":"message_start","message":{$message}}',
    ],
    errorFrame: 'event: error\ndata: {"message":"private"}',
    validFrame: '{"type":"future","extra":"你"}',
    expected: isA<AnthropicUnknownEvent>()
        .having((e) => e.data['extra'], 'extra', '你'),
  );

  protocol(
    'Responses',
    (sdk) => sdk.responses(responses),
    (sdk) => sdk.responsesStream(responses),
    badReplies: [
      '{$result,"output":[{"type":"message","content":[{"type":"output_text","text":1}]}]}',
      '{$result,"output":[{"type":42}]}',
      '{$result}',
    ],
    badEvents: [
      '{"type":"response.output_text.delta","delta":42}',
      '{"type":"response.completed"}',
      '{"type":"response.completed","response":{$result,"output":[{}]}}',
    ],
    errorFrame:
        'event: response.failed\ndata: {"response":{"status":"failed"}}',
    validFrame: '{"type":"response.output_text.delta","delta":"你","extra":0}',
    expected: isA<ResponsesEvent>().having((e) => e.delta, 'delta', '你'),
  );

  test('Anthropic error events throw even without an SSE event name', () async {
    const data =
        'data: {"type":"error","error":{"type":"busy","message":"private"}}\n\n';
    await expectLater(
        _reply(data).messagesStream(messages).toList(), throwsA(failure));
  });

  test('Responses failure keeps the original envelope in details', () async {
    const data =
        '{"type":"response.failed","response":{"error":{"code":"busy"}}}';
    await expectLater(
        _reply('data: $data\n\n').responsesStream(responses).first,
        throwsA(failure.having((e) => e.details, 'details', jsonDecode(data))));
  });

  test('request encoding failures are not response failures', () async {
    final request =
        ResponsesRequest(model: 'm', input: 'x', text: {'x': Object()});
    final sdk = _reply('{}');
    await expectLater(
        sdk.responses(request), throwsA(isA<JsonUnsupportedObjectError>()));
    await expectLater(sdk.responsesStream(request).toList(),
        throwsA(isA<JsonUnsupportedObjectError>()));
  });

  test('missing chat choices explain why output cannot be read', () async {
    const body = '{$completion,"extra":"private"}';
    final missing = throwsA(invalid.having((e) => e.message, 'diagnostic',
        allOf(contains('choices'), contains('text'), contains('tool'))));
    await expectLater(_reply(body).chat(chat), missing);
    await expectLater(
        _reply('data: $body\n\n').chatStream(chat).toList(), missing);
  });

  test('TTS redacts HTTP failures and retains rate limit metadata', () async {
    final sdk = _client(
      Stream.value(
          utf8.encode('{"error":{"message":"private","code":"private"}}')),
      status: 429,
      headers: {'retry-after': '3', 'x-request-id': 'request-1'},
    );
    await expectLater(
        sdk.tts(input: 'private'),
        throwsA(isA<MimoRateLimitException>()
            .having((e) => e.message, 'message', 'Speech request failed.')
            .having((e) => e.statusCode, 'status', 429)
            .having((e) => e.requestId, 'request ID', 'request-1')
            .having((e) => e.retryAfter, 'retry', const Duration(seconds: 3))
            .having((e) => e.errorCode, 'code', isNull)
            .having((e) => e.details, 'details', isNull)));
  });

  test('TTS redacts transport failures without retaining the cause', () async {
    final sdk = _client(Stream.error(http.ClientException('private')));
    await expectLater(
        sdk.tts(input: 'private'),
        throwsA(isA<MimoNetworkException>()
            .having((e) => e.message, 'message', 'Speech request failed.')
            .having((e) => e.details, 'details', isNull)));
  });

  for (final operation in ['ASR', 'TTS']) {
    Future<Object> speech(MimoClient sdk) => operation == 'ASR'
        ? sdk.transcribe(audio: [1])
        : sdk.tts(input: 'private');

    test('$operation rejects malformed replies without exposing data',
        () async {
      for (final body in [
        'private{',
        '{"choices":[]}',
        '{"choices":[{"message":{"content":42,"audio":{"data":"!private"}}}]}',
      ]) {
        await expectLater(speech(_reply(body)),
            throwsA(invalid.having((e) => e.details, 'details', isNull)));
      }
      await expectLater(speech(_client(Stream.value([255]))), throwsA(invalid));
      await expectLater(speech(_reply(error)),
          throwsA(failure.having((e) => e.details, 'details', isNull)));
      await expectLater(
          speech(_client(Stream.value(utf8.encode(error)), status: 400)),
          throwsA(isA<MimoApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having(
                  (e) => e.message, 'message', isNot(contains('private')))));
    });
  }
}
