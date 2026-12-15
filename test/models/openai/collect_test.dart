import 'dart:async';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

OpenAIChunk _chunk(List<OpenAIChunkChoice> choices,
        {String id = 'chat', String model = 'custom/v3', OpenAIUsage? usage}) =>
    OpenAIChunk(
      id: id,
      object: 'chat.completion.chunk',
      created: 42,
      model: model,
      choices: choices,
      usage: usage,
    );

OpenAIChunkChoice _choice(int index, Map<String, dynamic> delta,
        [String? finish]) =>
    OpenAIChunkChoice(
        index: index, delta: OpenAIDelta.fromJson(delta), finishReason: finish);

void main() {
  const usage =
      OpenAIUsage(promptTokens: 2, completionTokens: 1, totalTokens: 3);
  final stop = _choice(0, {}, 'stop');

  test('collects interleaved choices through terminal and usage-only chunks',
      () async {
    const last = OpenAIUsage(
      promptTokens: 2,
      completionTokens: 4,
      totalTokens: 6,
      completionTokensDetails: CompletionTokensDetails(reasoningTokens: 2),
    );
    final response = await Stream.fromIterable([
      _chunk([
        _choice(3, {'role': 'custom'}),
        _choice(0, {'reasoning_content': 'a '}),
      ], usage: usage),
      _chunk([
        _choice(0, {'reasoning_content': 'b', 'content': ' hi'}),
        _choice(3, {'content': '', 'reasoning_content': ''}, 'length'),
      ]),
      _chunk([
        _choice(0, {'content': ' '})
      ]),
      _chunk([stop]),
      _chunk([], usage: last),
      _chunk([]),
    ]).collect();

    expect(response.id, 'chat');
    expect(response.model, 'custom/v3');
    expect(response.created, 42);
    expect(response.object, 'chat.completion');
    expect(response.usage, same(last));
    expect(response.audio, isNull);
    expect(response.choices.map((c) => c.index), [0, 3]);
    final first = response.choices.first;
    expect(first.message.role, 'assistant');
    expect(response.text, ' hi ');
    expect(first.message.reasoningContent, 'a b');
    expect(first.message.toolCalls, isNull);
    expect(first.finishReason, 'stop');
    final other = response.choices.last;
    expect(other.message.role, 'custom');
    expect(other.message.content, '');
    expect(other.message.reasoningContent, '');
    expect(other.finishReason, 'length');
  });

  test('accumulator retains role-only events and usage with no text', () {
    final chat = OpenAIChatAccumulator()
      ..add(_chunk([
        _choice(0, {'role': 'custom'})
      ]))
      ..add(_chunk([stop], usage: usage));
    final result = chat.finish();
    final message = result.choices.single.message;
    expect(message.role, 'custom');
    expect(message.content, isNull);
    expect(message.reasoningContent, isNull);
    expect(result.usage, same(usage));
    expect(chat.finish, throwsStateError);
    expect(() => chat.add(_chunk([])), throwsStateError);
  });

  test('assembles parsed tool-only choices once, by choice then tool index',
      () async {
    Map<String, dynamic> call(int index, String id, String arguments) => {
          'index': index,
          'id': id,
          'type': 'function',
          'function': {'name': 'lookup', 'arguments': arguments},
        };
    final result = await Stream.fromIterable([
      _chunk([
        _choice(
            1,
            {
              'tool_calls': [call(0, 'other', '{}')]
            },
            'tool_calls'),
        _choice(0, {
          'tool_calls': [call(2, 'b', '{}'), call(0, 'a', '{"x":')]
        }),
      ]),
      _chunk([
        _choice(
            0,
            {
              'tool_calls': [
                {
                  'index': 0,
                  'function': {'arguments': '1}'}
                }
              ]
            },
            'tool_calls'),
      ]),
    ]).collect();
    final first = result.choices.first;
    expect(first.message.content, isNull);
    expect(first.finishReason, 'tool_calls');
    final calls = first.message.toolCalls!;
    expect(calls.map((c) => c.id), ['a', 'b']);
    expect(calls.first.function.arguments, '{"x":1}');
    expect(calls.last.function.arguments, '{}');
    expect(result.choices.last.message.toolCalls!.single.id, 'other');
  });

  test('uses array positions for manually constructed legacy toolCalls',
      () async {
    OpenAIToolCall call(String id, String arguments) => OpenAIToolCall(
        id: id,
        type: 'function',
        function: OpenAIToolCallFunction(name: 'lookup', arguments: arguments));
    OpenAIChunk legacy(List<OpenAIToolCall> calls) => _chunk([
          OpenAIChunkChoice(index: 0, delta: OpenAIDelta(toolCalls: calls)),
        ]);
    final response = await Stream.fromIterable([
      legacy([call('a', '{'), call('b', '{}')]),
      legacy([call('a', '}')]),
      _chunk([_choice(0, {}, 'tool_calls')]),
    ]).collect();
    final calls = response.choices.single.message.toolCalls!;
    expect(calls.map((c) => c.id), ['a', 'b']);
    expect(calls.map((c) => c.function.arguments), ['{}', '{}']);
  });

  test('rejects empty, usage-only, truncated and inconsistent streams',
      () async {
    final start = _chunk([
      _choice(0, {'role': 'assistant'})
    ]);
    final done = _chunk([stop]);
    for (final chunks in <List<OpenAIChunk>>[
      [],
      [_chunk([], usage: usage)],
      [start],
      [
        _chunk([
          stop,
          _choice(1, {'content': 'unfinished'})
        ])
      ],
      [
        _chunk([_choice(0, {}, ' ')])
      ],
      [
        _chunk([_choice(-1, {}, 'stop')])
      ],
      [
        start,
        _chunk([
          _choice(0, {'role': 'other'}, 'stop')
        ])
      ],
      [done, _chunk([], id: 'private', usage: usage)],
      [
        start,
        _chunk([stop], model: 'private')
      ],
      [
        done,
        _chunk([
          _choice(0, {'content': 'late'}, 'length')
        ])
      ],
      [
        _chunk([
          _choice(
              0,
              {
                'tool_calls': [
                  {'index': 0, 'id': 'private'}
                ]
              },
              'tool_calls')
        ])
      ],
    ]) {
      await expectLater(
          Stream.fromIterable(chunks).collect(),
          throwsA(isA<StateError>().having(
              (e) => e.message, 'message', isNot(contains('private')))));
    }
  });

  test('rejects missing response identity and missing promised calls',
      () async {
    for (final chunk in [
      _chunk([stop], id: ' '),
      _chunk([stop], model: ''),
      _chunk([_choice(0, {}, 'tool_calls')]),
      _chunk([
        _choice(0, {'tool_calls': []}, 'tool_calls')
      ]),
    ]) {
      await expectLater(Stream.value(chunk).collect(), throwsStateError);
    }
  });

  test('propagates the original upstream error and cancels before EOF',
      () async {
    final source = StreamController<OpenAIChunk>();
    addTearDown(source.close);
    final error = Exception('upstream');
    final result = source.stream.collect();
    source
      ..add(_chunk([stop]))
      ..addError(error);
    await expectLater(result, throwsA(same(error)));
    expect(source.hasListener, isFalse);
  });

  test('cancels immediately on inconsistent chunks', () async {
    final source = StreamController<OpenAIChunk>();
    addTearDown(source.close);
    final result = source.stream.collect();
    source
      ..add(_chunk([stop]))
      ..add(_chunk([], id: 'other'));
    await expectLater(result, throwsStateError);
    expect(source.hasListener, isFalse);
  });

  OpenAIChunk audio(Map<String, dynamic> fields) => _chunk([
        _choice(0, {'audio': fields})
      ]);

  test('joins independently padded audio bytes and transcript fragments',
      () async {
    final result = await Stream.fromIterable([
      audio({'id': 'a', 'data': 'AQ==', 'transcript': 'a '}),
      audio({'data': 'AgM='}),
      audio({'id': 'a', 'transcript': 'b'}),
      _chunk([stop]),
    ]).collect();
    expect(result.audio!.id, 'a');
    expect(result.audio!.data, 'AQID');
    expect(result.audio!.transcript, 'a b');
    expect(result.choices.single.message.content, isNull);
    final empty = await Stream.fromIterable([
      audio({'data': ''}),
      _chunk([stop]),
    ]).collect();
    expect(empty.audio!.data, '');
    expect(empty.audio!.transcript, isNull);
  });

  test('rejects conflicting, ambiguous and malformed audio safely', () async {
    final first = audio({'id': 'a'});
    for (final chunks in [
      [
        first,
        audio({'id': 'b'}),
        _chunk([stop])
      ],
      [
        first,
        _chunk([stop, _choice(1, {}, 'stop')])
      ],
      [
        _chunk([_choice(1, {}, 'stop')]),
        first,
        _chunk([stop])
      ],
    ]) {
      await expectLater(
          Stream.fromIterable(chunks).collect(), throwsStateError);
    }
    await expectLater(
        Stream.fromIterable([
          audio({'data': '!private'}),
          _chunk([stop])
        ]).collect(),
        throwsA(isA<FormatException>()
            .having((e) => e.source, 'source', isNull)
            .having((e) => e.message, 'message', isNot(contains('private')))));
  });
}
