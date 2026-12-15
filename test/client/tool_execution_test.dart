import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

Map<String, dynamic> call(String id,
        {String name = 'lookup', Object? arguments = '{}'}) =>
    {
      'id': id,
      'type': 'function',
      'function': {'name': name, 'arguments': arguments},
    };

Map<String, dynamic> choice({
  List<Object?>? calls,
  String? finish = 'tool_calls',
  int index = 0,
  Map<String, dynamic> fields = const {},
}) =>
    {
      'index': index,
      if (finish != null) 'finish_reason': finish,
      'message': {
        'role': 'assistant',
        if (calls != null) 'tool_calls': calls,
        ...fields,
      },
    };

http.Response reply(List<Object?> choices) => http.Response.bytes(
      utf8.encode(jsonEncode({
        'id': 'test',
        'object': 'chat.completion',
        'created': 0,
        'model': 'model',
        'choices': choices,
      })),
      200,
    );

http.Response batch(List<Object?> calls) => reply([choice(calls: calls)]);

void main() {
  late MimoClient client;
  late List<http.Response> replies;
  late List<Map<String, dynamic>> bodies;
  late int invoked;
  late MimoTool lookup;
  final done = reply([
    choice(finish: 'stop', fields: {'content': ' final '}),
  ]);
  final safe = isA<MimoException>()
      .having((e) => e.toString(), 'error', isNot(contains('private')))
      .having((e) => e.details, 'details', isNull);

  setUp(() {
    invoked = 0;
    replies = [];
    bodies = [];
    lookup = MimoTool(
      name: 'lookup',
      parameters: const {'type': 'object'},
      execute: (_) => ++invoked,
    );
    client = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/v1/chat/completions');
        bodies.add(jsonDecode(utf8.decode(request.bodyBytes)));
        return replies.removeAt(0);
      }),
    );
  });
  tearDown(() => client.dispose());

  test('snapshots registrations and replays complete rounds in order',
      () async {
    final events = <String>[];
    final arguments = <Map<String, dynamic>>[];
    final schema = {
      'type': 'object',
      'properties': {
        'city': {'type': 'string'}
      },
    };
    final tools = [
      MimoTool(
        name: 'lookup',
        description: 'Find city',
        parameters: schema,
        execute: (args) async {
          events.add('start');
          arguments.add(args);
          await Future<void>.delayed(Duration.zero);
          events.add('end');
          return ' Taipei ';
        },
      ),
      MimoTool(
        name: 'count',
        parameters: const {},
        execute: (args) {
          events.add('count');
          arguments.add(args);
          return args.isEmpty ? {'total': 2} : null;
        },
      ),
    ];
    final first = choice(
      calls: [
        call('a', arguments: ' { "city": "臺北" } '),
        call('b', name: 'count'),
      ],
      fields: {'content': 'provisional', 'reasoning_content': 'thinking'},
    );
    final second = choice(
      calls: [call('c', name: 'count', arguments: '{"next":true}')],
      fields: {'name': 'assistant_name', 'content': null},
    );
    replies.addAll([
      reply([
        choice(index: 1, calls: [call('ignored')]),
        first
      ]),
      reply([second]),
      done,
    ]);
    final result = client.generateText('query',
        tools: tools,
        system: 'brief',
        model: 'custom/V3',
        temperature: 0.2,
        maxCompletionTokens: 50,
        maxSteps: 3);
    tools.clear();
    (schema['properties'] as Map).clear();
    expect(await result, ' final ');
    expect(events, ['start', 'end', 'count', 'count']);
    expect(arguments, [
      {'city': '臺北'},
      {},
      {'next': true},
    ]);

    const initial = [
      {'role': 'system', 'content': 'brief'},
      {'role': 'user', 'content': 'query'},
    ];
    final followUp = [
      ...initial,
      first['message'],
      {'role': 'tool', 'tool_call_id': 'a', 'content': ' Taipei '},
      {'role': 'tool', 'tool_call_id': 'b', 'content': '{"total":2}'},
    ];
    expect(bodies.map((b) => b.remove('messages')).toList(), [
      initial,
      followUp,
      [
        ...followUp,
        second['message'],
        {'role': 'tool', 'tool_call_id': 'c', 'content': 'null'},
      ],
    ]);
    expect(
        bodies,
        everyElement(equals({
          'model': 'custom/V3',
          'temperature': 0.2,
          'max_completion_tokens': 50,
          'stream': false,
          'tools': [
            {
              'type': 'function',
              'function': {
                'name': 'lookup',
                'description': 'Find city',
                'parameters': {
                  'type': 'object',
                  'properties': {
                    'city': {'type': 'string'}
                  },
                },
                'strict': false,
              },
            },
            {
              'type': 'function',
              'function': {'name': 'count', 'parameters': {}, 'strict': false},
            },
          ],
        })));
  });

  test('omitted and empty tools retain the original one-request text path',
      () async {
    final text = reply([
      choice(calls: [call('a')], fields: {'content': 'plain'}),
    ]);
    replies.addAll([text, text]);
    expect(await client.generateText('query'), 'plain');
    expect(await client.generateText('query', tools: []), 'plain');
    expect(bodies, hasLength(2));
    expect(bodies, everyElement(isNot(contains('tools'))));
  });

  test('invalid registrations and step limits fail before HTTP', () async {
    for (final tools in [
      [lookup, lookup],
      for (final name in ['', ' ', ' private', 'a b', 'x' * 65])
        [MimoTool(name: name, parameters: const {}, execute: (_) => 1)],
      for (final schema in [
        {'type': 'array'},
        {'private': Object()},
      ])
        [MimoTool(name: 'test', parameters: schema, execute: (_) => 1)],
    ]) {
      await expectLater(
          client.generateText('query', tools: tools),
          throwsA(isA<ArgumentError>().having(
              (e) => e.toString(), 'error', isNot(contains('private')))));
    }
    for (final steps in [0, -1]) {
      await expectLater(
          client.generateText('query', maxSteps: steps), throwsArgumentError);
      await expectLater(
          client.generateText('query', tools: [lookup], maxSteps: steps),
          throwsArgumentError);
    }
    expect(bodies, isEmpty);
  });

  Future<void> reject(http.Response response) async {
    replies.add(response);
    await expectLater(
        client.generateText('private', tools: [lookup]), throwsA(safe));
    expect(invoked, 0);
  }

  test('rejects a whole batch for an invalid second call', () async {
    for (final invalid in [
      call('b', name: 'private_unknown'),
      call('a'),
      call(' \t'),
      {...call('b'), 'type': 'web_search'},
      {
        ...call('b'),
        'id': {'private': 1}
      },
      {...call('b'), 'function': 'private'},
      for (final args in [
        '',
        ' ',
        'null',
        '[]',
        'true',
        '42',
        '"private"',
        '{"private":',
        '{} {}',
        {'private': 1},
        null,
      ])
        call('b', arguments: args),
    ]) {
      await reject(batch([call('a'), invalid]));
    }
  });

  test('rejects invalid, refused and unfinished choices before any invocation',
      () async {
    final calls = [call('a'), call('b')];
    final valid = choice(calls: calls);
    for (final choices in [
      [],
      [choice(index: 1, calls: calls)],
      [
        {...valid, 'index': 0.5}
      ],
      [valid, valid],
      [
        choice(calls: calls, fields: {'role': 'user'})
      ],
      [
        choice(calls: calls, fields: {'refusal': ' private refusal '})
      ],
      [
        choice(calls: calls, fields: {'content': 123})
      ],
      [
        choice(calls: calls, fields: {
          'content': [
            {'type': 'refusal', 'refusal': 'private'},
          ],
        })
      ],
      [
        choice(calls: calls, fields: {'tool_call_id': 'private'})
      ],
      for (final reason in [null, 'length', 'content_filter', 'stop', 'other'])
        [choice(calls: calls, finish: reason)],
      [
        choice(calls: [], fields: {'content': 'private'})
      ],
      [
        choice(finish: 'stop', fields: {'content': '  '})
      ],
      for (final reason in [null, 'length', 'content_filter', 'tool_calls'])
        [
          choice(finish: reason, fields: {'content': 'private'})
        ],
      for (final fields in [
        {'role': 'tool'},
        {'refusal': 'private'}
      ])
        [
          choice(finish: 'stop', fields: {'content': 'private', ...fields})
        ],
    ]) {
      await reject(reply(choices));
    }
  });

  test('rejects reused IDs across rounds before starting the new batch',
      () async {
    replies.addAll([
      batch([call('a')]),
      batch([call('b'), call('a')])
    ]);
    await expectLater(
        client.generateText('query', tools: [lookup]), throwsA(safe));
    expect(invoked, 1);
    expect(bodies, hasLength(2));
  });

  final toolFailure = throwsA(allOf(safe, isA<MimoToolException>()));

  test('one step allows final text but no callbacks', () async {
    replies.addAll([
      done,
      batch([call('a'), call('b')])
    ]);
    Future<String> run() =>
        client.generateText('query', tools: [lookup], maxSteps: 1);
    expect(await run(), ' final ');
    await expectLater(run(), toolFailure);
    expect(invoked, 0);
    expect(bodies, hasLength(2));
  });

  test('default five model requests leave four opportunities to run tools',
      () async {
    for (var i = 0; i < 5; i++) {
      replies.add(batch([call('id$i')]));
    }
    await expectLater(
        client.generateText('query', tools: [lookup]), toolFailure);
    expect(invoked, 4);
    expect(bodies, hasLength(5));
  });

  for (final extra in [0, 1]) {
    test('preflights the cumulative callback limit with ${32 + extra} calls',
        () async {
      replies.addAll([
        batch([call('first')]),
        batch([for (var i = 0; i < 31 + extra; i++) call('id$i')]),
        done,
      ]);
      final result = client.generateText('query', tools: [lookup]);
      if (extra == 0) {
        expect(await result, ' final ');
        expect(invoked, 32);
      } else {
        await expectLater(result, toolFailure);
        expect(invoked, 1);
        expect(bodies, hasLength(2));
      }
    });
  }

  test('callback or encoding failure stops the batch and hides payloads',
      () async {
    for (final fail in <FutureOr<Object?> Function()>[
      () => throw StateError('private'),
      () async => throw const FormatException('private'),
      () => {'private': Object()},
    ]) {
      final tool =
          MimoTool(name: 'fail', parameters: const {}, execute: (_) => fail());
      replies.add(batch([
        call('first'),
        call('private', name: 'fail', arguments: '{"private":1}'),
        call('last'),
      ]));
      final before = invoked;
      await expectLater(
          client.generateText('private', tools: [lookup, tool]), toolFailure);
      expect(invoked, before + 1);
    }
    expect(bodies, hasLength(3));
  });

  test('keeps upstream failure types and retry hints without payloads',
      () async {
    const error = '{"error":{"message":"private","code":"private"}}';
    replies.addAll([
      batch([call('first')]),
      http.Response(error, 429, headers: {'retry-after': '3'}),
      http.Response(error, 200),
      http.Response(error, 401),
    ]);
    for (final failure in [
      isA<MimoRateLimitException>()
          .having((e) => e.retryAfter, 'retry', const Duration(seconds: 3))
          .having((e) => e.errorCode, 'code', isNull),
      isA<MimoApiException>().having((e) => e.statusCode, 'status', 200),
      isA<MimoAuthenticationException>(),
    ]) {
      await expectLater(client.generateText('query', tools: [lookup]),
          throwsA(allOf(safe, failure)));
    }
    expect(invoked, 1);
    expect(bodies, hasLength(4));
  });
}
