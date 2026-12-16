import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

void main() {
  const metadata = {
    'id': 'test',
    'model': 'model',
    'object': 'chat.completion',
    'created': 0,
  };
  Map<String, dynamic> choice(int index, Object? content) => {
        'index': index,
        'message': {'role': 'assistant', 'content': content},
      };
  Map<String, dynamic> delta(Map<String, dynamic> fields, {int index = 0}) =>
      {'index': index, 'delta': fields};

  late MimoClient client;
  late http.Response response;
  late List<Map<String, dynamic>> bodies;

  setUp(() {
    bodies = [];
    client = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/v1/chat/completions');
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return response;
      }),
    );
  });
  tearDown(() => client.dispose());

  test('withApiKey sets the key and rejects blank keys', () {
    final configured = MimoClient.withApiKey('test');
    addTearDown(configured.dispose);
    expect(configured.config.apiKey, 'test');
    expect(() => MimoClient.withApiKey(' \t'), throwsArgumentError);
  });

  test('latestPro sends the concrete model ID', () async {
    response = http.Response(
        jsonEncode({
          ...metadata,
          'choices': [choice(0, 'Hello')],
        }),
        200);
    await client.generateText('Hi', model: MimoModel.latestPro.id);
    expect(bodies.single['model'], 'mimo-v2.6-pro');
  });

  for (final stream in [false, true]) {
    for (final custom in [false, true]) {
      test('text payload stream=$stream custom=$custom selects index 0',
          () async {
        final payload = {
          ...metadata,
          if (stream) 'object': 'chat.completion.chunk',
          'choices': stream
              ? [
                  delta({'content': 'other'}, index: 1),
                  delta({'content': ' hi '})
                ]
              : [choice(1, 'other'), choice(0, ' hi ')],
        };
        final json = jsonEncode(payload);
        response = http.Response(
            stream ? 'data: $json\n\ndata: [DONE]\n\n' : json, 200);
        final model = custom ? 'custom/V3' : null;
        final system = custom ? 'Be brief' : null;
        final temperature = custom ? 0.2 : null;
        final limit = custom ? 50 : null;
        if (stream) {
          await expectLater(
            client.streamText('Hi',
                model: model,
                system: system,
                temperature: temperature,
                maxCompletionTokens: limit),
            emitsInOrder([' hi ', emitsDone]),
          );
        } else {
          expect(
              await client.generateText('Hi',
                  model: model,
                  system: system,
                  temperature: temperature,
                  maxCompletionTokens: limit),
              ' hi ');
        }
        expect(bodies.single, {
          'model': model ?? 'mimo-v2.6-flash',
          'stream': stream,
          'messages': [
            if (custom) {'role': 'system', 'content': 'Be brief'},
            {'role': 'user', 'content': 'Hi'},
          ],
          if (custom) 'temperature': 0.2,
          if (custom) 'max_completion_tokens': 50,
        });
      });
    }
  }

  test('absent plain text is nullable on chat and an error on generateText',
      () async {
    for (final choices in [
      null,
      [],
      [choice(1, 'other')],
      [choice(0, null)],
      [choice(0, '')],
      [
        choice(0, [
          {'type': 'text', 'text': 'part'}
        ])
      ],
      [
        {
          'index': 0,
          'message': {'role': 'assistant', 'reasoning_content': 'hidden'},
        },
      ],
    ]) {
      final payload = {...metadata, if (choices != null) 'choices': choices};
      expect(OpenAIChatResponse.fromJson(payload).text, isNull);
      response = http.Response(jsonEncode(payload), 200);
      await expectLater(
          client.generateText('Hi'),
          throwsA(isA<MimoInvalidResponseException>()
              .having((e) => e.message, 'message', contains('text'))));
    }
  });

  test('textDeltas skips non-text events and keeps spaces and errors',
      () async {
    OpenAIChunk chunk(Map<String, dynamic> fields) => OpenAIChunk.fromJson({
          ...metadata,
          'choices': [delta(fields)]
        });
    final source = StreamController<OpenAIChunk>();
    final error = StateError('upstream');
    final result = expectLater(source.stream.textDeltas(),
        emitsInOrder(['a', ' ', emitsError(same(error)), 'b', emitsDone]));
    source
      ..add(chunk({'role': 'assistant'}))
      ..add(chunk({'content': ''}))
      ..add(chunk({'reasoning_content': 'hidden'}))
      ..add(chunk({
        'audio': {'transcript': 'hidden'}
      }))
      ..add(chunk({
        'tool_calls': [
          {
            'id': 'call',
            'type': 'function',
            'function': {'name': 'fn', 'arguments': '{}'}
          },
        ]
      }))
      ..add(chunk({'content': 'a'}))
      ..add(chunk({'content': ' '}))
      ..addError(error)
      ..add(chunk({'content': 'b'}))
      ..add(OpenAIChunk.fromJson({
        ...metadata,
        'choices': [],
        'usage': {
          'prompt_tokens': 1,
          'completion_tokens': 2,
          'total_tokens': 3
        },
      }));
    await source.close();
    await result;
  });

  test('first delta arrives before close and cancels upstream', () async {
    var cancelled = false;
    final source =
        StreamController<OpenAIChunk>(onCancel: () => cancelled = true);
    addTearDown(source.close);
    final first = source.stream.textDeltas().first;
    source.add(OpenAIChunk.fromJson({
      ...metadata,
      'choices': [
        delta({'content': 'first'})
      ],
    }));
    expect(await first, 'first');
    expect(cancelled, isTrue);
  });

  test('both helpers preserve mapped HTTP errors', () async {
    response = http.Response('Unauthorized', 401);
    await expectLater(
        client.generateText('Hi'), throwsA(isA<MimoAuthenticationException>()));
    await expectLater(client.streamText('Hi'),
        emitsError(isA<MimoAuthenticationException>()));
  });

  test('rejects blank prompts and model IDs before sending', () async {
    await expectLater(client.generateText(' '), throwsArgumentError);
    await expectLater(
        client.generateText('Hi', model: ''), throwsArgumentError);
    expect(() => client.streamText(' '), throwsArgumentError);
    expect(() => client.streamText('Hi', model: '\t'), throwsArgumentError);
    await expectLater(
        client.tts(input: 'Hi', modelId: ' '), throwsArgumentError);
    expect(bodies, isEmpty);
  });

  test('speech accepts the enum and gives modelId precedence', () async {
    response = http.Response(
        '{"choices":[{"message":{"audio":{"data":"AQID"}}}]}', 200);
    await client.tts(input: 'Hi', model: MimoModel.mimoV25Tts);
    await client.tts(
        input: 'Hi', model: MimoModel.mimoV25Tts, modelId: 'custom/TTS');
    expect(
        bodies.map((body) => body['model']), ['mimo-v2.5-tts', 'custom/TTS']);
  });
}
