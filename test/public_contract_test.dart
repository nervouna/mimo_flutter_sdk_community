import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

const _config = MimoClientConfig(apiKey: 'offline');
const _reply = '{"id":"c","object":"chat.completion","created":0,"model":"m",'
    '"choices":[{"index":0,"message":{"role":"assistant","content":"one"},'
    '"finish_reason":"stop"}]}';
const _stream = 'data: {"id":"c","object":"chat.completion.chunk","created":0,'
    '"model":"m","choices":[{"index":0,"delta":{"content":"two"},'
    '"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n';

void main() {
  final chat = OpenAIChatRequest(
    model: 'custom/chat',
    messages: [OpenAIMessage.user('Hi')],
  );
  final messages = AnthropicMessagesRequest(
    model: 'custom/messages',
    maxTokens: 8,
    messages: [AnthropicMessage.user('Hi')],
  );

  // Dynamic dispatch lets these negative API checks compile after removal.
  final missing = throwsA(isA<NoSuchMethodError>());
  test('transport injection is absent from configuration', () {
    expect(
      () => Function.apply(MimoClientConfig.new, [], {
        #apiKey: 'offline',
        #httpClient: null,
      }),
      missing,
    );
    expect(() => (_config as dynamic).httpClient, missing);
  });

  test('chat requests have no streaming option', () {
    expect(
      () => Function.apply(OpenAIChatRequest.new, [], {
        #model: chat.model,
        #messages: chat.messages,
        #stream: true,
      }),
      missing,
    );
    expect(() => (chat as dynamic).stream, missing);
  });

  test('messages requests have no streaming option', () {
    expect(
      () => Function.apply(AnthropicMessagesRequest.new, [], {
        #model: messages.model,
        #messages: messages.messages,
        #maxTokens: messages.maxTokens,
        #stream: true,
      }),
      missing,
    );
    expect(() => (messages as dynamic).stream, missing);
  });

  test('manual stream flags affect only the returned JSON', () {
    final chatBody = chat.toJson()..['stream'] = true;
    final messagesBody = messages.toJson()..['stream'] = true;
    expect(chatBody['stream'], isTrue);
    expect(messagesBody['stream'], isTrue);
    expect(chat.toJson()['stream'], isFalse);
    expect(messages.toJson()['stream'], isFalse);
  });

  group('one transport for both protocols', () {
    final requests = <http.Request>[];
    final replies = <http.Response>[];
    late MimoClient client;

    setUp(() {
      requests.clear();
      replies.clear();
      client = MimoClient(
        config: _config,
        httpClient: MockClient((request) async {
          requests.add(request);
          return replies.removeAt(0);
        }),
      );
    });
    tearDown(() => client.dispose());

    List<Map<String, dynamic>> bodies() => [
          for (final request in requests)
            jsonDecode(utf8.decode(request.bodyBytes)) as Map<String, dynamic>,
        ];

    test('each method selects its wire flag for the same request', () async {
      replies.addAll([
        http.Response(_reply, 200),
        http.Response(_stream, 200),
        http.Response(
            '{"id":"a","type":"message","role":"assistant",'
            '"model":"m","content":[]}',
            200),
        http.Response('data: {"type":"message_stop"}\n\n', 200),
      ]);

      expect(client.config, same(_config));
      expect((await client.chat(chat)).text, 'one');
      expect((await client.chatStream(chat).collect()).text, 'two');
      expect((await client.messages(messages)).id, 'a');
      expect(await client.messagesStream(messages).single,
          isA<AnthropicMessageStopEvent>());

      expect(requests.map((r) => r.url.path), [
        '/v1/chat/completions',
        '/v1/chat/completions',
        '/anthropic/v1/messages',
        '/anthropic/v1/messages',
      ]);
      expect(bodies(), [
        {...chat.toJson(), 'model': 'custom/chat', 'stream': false},
        {...chat.toJson(), 'model': 'custom/chat', 'stream': true},
        {...messages.toJson(), 'model': 'custom/messages', 'stream': false},
        {...messages.toJson(), 'model': 'custom/messages', 'stream': true},
      ]);
      expect(chat.toJson()['stream'], isFalse);
      expect(messages.toJson()['stream'], isFalse);
    });

    test('text helpers and sessions preserve defaults, IDs and history',
        () async {
      for (final reply in [_reply, _stream, _reply, _stream]) {
        replies.add(http.Response(reply, 200));
      }
      expect(await client.generateText('Hi'), 'one');
      expect(await client.streamText('Hi', model: 'custom/text').join(), 'two');

      final ChatSession session = client.startChat(model: 'custom/session');
      expect((await session.sendMessage('A')).text, 'one');
      expect(await session.sendMessageStream('B').join(), 'two');
      expect(session.history.map((m) => m.content), ['A', 'one', 'B', 'two']);
      final sent = bodies();
      expect(sent.map((b) => b['model']), [
        'mimo-v2.6-flash',
        'custom/text',
        'custom/session',
        'custom/session',
      ]);
      expect(sent.map((b) => b['stream']), [false, true, false, true]);
      expect(sent.last['messages'], [
        {'role': 'user', 'content': 'A'},
        {'role': 'assistant', 'content': 'one'},
        {'role': 'user', 'content': 'B'},
      ]);
    });

    test('HTTP failures surface typed errors for regular and streaming calls',
        () async {
      replies.addAll([
        http.Response('Unauthorized', 401),
        http.Response('Busy', 429, headers: {'retry-after': '2'}),
      ]);
      await expectLater(client.chat(chat),
          throwsA(isA<MimoAuthenticationException>()));
      await expectLater(
        client.messagesStream(messages),
        emitsError(isA<MimoRateLimitException>().having(
            (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 2))),
      );
      expect(requests, hasLength(2));
    });
  });

  test('public SSE and JSON helpers decode event data', () {
    const event = AnthropicSseData(
      eventType: 'message_stop',
      json: {'type': 'message_stop'},
    );
    expect(JsonExtractor.string(event.json, 'type'), event.eventType);
    expect(AnthropicStreamEvent.fromJson(event.json),
        isA<AnthropicMessageStopEvent>());
  });
}
