import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

void main() {
  test('chatStream keeps split UTF-8 and JSON separate by choice and tool',
      () async {
    Map<String, dynamic> choice(int index, List<Map<String, dynamic>> calls) =>
        {
          'index': index,
          'delta': {'tool_calls': calls},
        };
    Map<String, dynamic> start(int index, String id, String arguments) => {
          'index': index,
          'id': id,
          'type': 'function',
          'function': {'name': 'lookup', 'arguments': arguments},
        };
    Map<String, dynamic> part(int index, String arguments) => {
          'index': index,
          'function': {'arguments': arguments},
        };

    final events = [
      [
        choice(1, [start(0, 'a', '{"city":"台')]),
        choice(0, [start(1, 'b', '{'), start(0, 'c', '')]),
      ],
      [
        choice(0, [part(0, '{"count":'), part(1, '}')]),
        choice(1, [part(0, '北🌧️"}')]),
      ],
      [
        choice(0, [part(0, '42}')]),
      ],
    ];
    final sse = StringBuffer();
    for (final choices in events) {
      final chunk = {
        'id': 'chat',
        'object': 'chat.completion.chunk',
        'created': 0,
        'model': 'model',
        'choices': choices,
      };
      sse.write('data: ${jsonEncode(chunk)}\n\n');
    }
    sse.write('data: [DONE]\n\n');
    final bytes = utf8.encode(sse.toString());
    final client = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: MockClient.streaming((request, body) async {
        await body.drain<void>();
        return http.StreamedResponse(
            Stream.fromIterable(bytes.map((byte) => [byte])), 200);
      }),
    );
    addTearDown(client.dispose);

    final request = OpenAIChatRequest(
        model: 'model', messages: [OpenAIMessage.user('Hi')]);
    final byChoice = <int, OpenAIToolCallAccumulator>{};
    await for (final chunk in client.chatStream(request)) {
      for (final choice in chunk.choices) {
        final calls = byChoice.putIfAbsent(
            choice.index, OpenAIToolCallAccumulator.new);
        choice.delta.toolCallDeltas!.forEach(calls.add);
      }
    }
    final first = byChoice[0]!.finish();
    expect(first.map((call) => call.id), ['c', 'b']);
    expect(first.first.function.parseArguments(), {'count': 42});
    expect(first.last.function.parseArguments(), isEmpty);
    final other = byChoice[1]!.finish().single;
    expect(other.id, 'a');
    expect(other.function.parseArguments(), {'city': '台北🌧️'});
  });
}
