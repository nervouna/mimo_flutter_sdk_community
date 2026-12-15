import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

class _City {
  _City.fromJson(Map<String, dynamic> json)
      : name = json['city']['names'][0] as String;

  final String name;
}

void main() {
  late MimoClient client;
  late http.Response response;
  late List<Object?> bodies;

  setUp(() {
    bodies = [];
    client = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/v1/chat/completions');
        bodies.add(jsonDecode(utf8.decode(request.bodyBytes)));
        return response;
      }),
    );
  });
  tearDown(() => client.dispose());

  Map<String, dynamic> choice(Object? content,
          {int index = 0, String? finish, String? refusal}) =>
      {
        'index': index,
        'finish_reason': finish,
        'message': {
          'role': 'assistant',
          'content': content,
          if (refusal != null) 'refusal': refusal,
        },
      };

  void reply(List<Object?> choices) {
    response = http.Response.bytes(
        utf8.encode(jsonEncode({
          'id': 'test',
          'object': 'chat.completion',
          'created': 0,
          'model': 'model',
          'choices': choices,
        })),
        200);
  }

  for (final custom in [false, true]) {
    test('maps nested Unicode from choice zero with custom=$custom', () async {
      reply([
        choice('other', index: 1, finish: 'length'),
        choice(' {"city":{"names":["臺北"]}} ', finish: 'stop'),
      ]);
      const prompt = ' Find a city. ';
      var calls = 0;
      final city = await client.generateObject<_City>(
        prompt: prompt,
        fromJson: (json) {
          calls++;
          return _City.fromJson(json);
        },
        model: custom ? 'custom/V3' : null,
        system: custom ? ' Use local names. ' : null,
        temperature: custom ? 0.2 : null,
        maxCompletionTokens: custom ? 50 : null,
      );
      expect(city.name, '臺北');
      expect(calls, 1);
      expect(bodies.single, {
        'model': custom ? 'custom/V3' : 'mimo-v2.6-flash',
        'stream': false,
        'response_format': {'type': 'json_object'},
        'messages': [
          if (custom) {'role': 'system', 'content': ' Use local names. '},
          {'role': 'system', 'content': 'Return exactly one JSON object.'},
          {'role': 'user', 'content': prompt},
        ],
        if (custom) 'temperature': 0.2,
        if (custom) 'max_completion_tokens': 50,
      });
    });
  }

  test('rejects non-objects before calling the typed converter', () async {
    for (final value in ['[{}]', 'null', '42', 'true', '"text"']) {
      reply([choice(value)]);
      await expectLater(
        client.generateObject<_City>(prompt: 'City', fromJson: _City.fromJson),
        throwsA(isA<MimoInvalidResponseException>()),
      );
    }
  });

  test('rejects missing, malformed, truncated and refused output safely',
      () async {
    var calls = 0;
    for (final choices in [
      <Object?>[],
      [choice('{}', index: 1)],
      [choice(null)],
      [choice('')],
      [choice('   ')],
      [choice('private')],
      [choice('{"private":')],
      [choice('```json\n{"private":1}\n```')],
      [choice('{} {}')],
      [choice('{"private":1}', finish: 'length')],
      [choice('{}', finish: 'content_filter')],
      [choice(null, refusal: 'private', finish: 'stop')],
    ]) {
      reply(choices);
      await expectLater(
        client.generateObject(prompt: 'City', fromJson: (_) => calls++),
        throwsA(isA<MimoInvalidResponseException>()
            .having((e) => e.message, 'message', isNot(contains('private')))
            .having((e) => e.details, 'details', isNull)),
      );
    }
    expect(calls, 0);
  });

  for (final scenario in {
    'explicit refusal': {'refusal': ' private refusal '},
    'non-assistant role': {'role': 'user'},
    'tool calls': {
      'tool_calls': [
        {
          'id': 'private-id',
          'type': 'function',
          'function': {'name': 'private_tool', 'arguments': '{}'},
        },
      ],
    },
  }.entries) {
    test('rejects valid JSON with ${scenario.key} before conversion', () async {
      final item = choice('{"private":1}', finish: 'stop');
      (item['message'] as Map<String, dynamic>).addAll(scenario.value);
      reply([item]);
      var calls = 0;
      await expectLater(
        client.generateObject(prompt: 'City', fromJson: (_) => calls++),
        throwsA(isA<MimoInvalidResponseException>()
            .having((e) => e.toString(), 'error', isNot(contains('private')))
            .having((e) => e.details, 'details', isNull)),
      );
      expect(calls, 0);
    });
  }

  test('retains refusal only when reading a provider message', () {
    final message = OpenAIMessage.fromJson({
      'role': 'assistant',
      'content': '{}',
      'refusal': ' declined ',
    });
    expect(message.refusal, ' declined ');
    expect(message.toJson(), {'role': 'assistant', 'content': '{}'});
    expect(OpenAIMessage.assistant('{}').refusal, isNull);
  });

  test('accepts a blank refusal on an assistant object', () async {
    reply([choice('{}', refusal: '  ', finish: 'stop')]);
    expect(
        await client.generateObject(prompt: 'City', fromJson: (json) => json),
        isEmpty);
  });

  test('propagates the original converter exception exactly once', () async {
    reply([choice('{}')]);
    const error = FormatException('missing city');
    var calls = 0;
    await expectLater(
      client.generateObject<_City>(
        prompt: 'City',
        fromJson: (_) {
          calls++;
          throw error;
        },
      ),
      throwsA(same(error)),
    );
    expect(calls, 1);
  });

  test('preserves mapped HTTP errors', () async {
    response = http.Response('Unauthorized', 401);
    await expectLater(
      client.generateObject(prompt: 'City', fromJson: _City.fromJson),
      throwsA(isA<MimoAuthenticationException>()),
    );
  });

  test('rejects blank prompts and models before sending', () async {
    await expectLater(
        client.generateObject(prompt: ' ', fromJson: _City.fromJson),
        throwsArgumentError);
    await expectLater(
        client.generateObject(
            prompt: 'City', model: ' ', fromJson: _City.fromJson),
        throwsArgumentError);
    expect(bodies, isEmpty);
  });
}
