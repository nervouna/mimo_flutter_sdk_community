import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

void main() {
  const complete = {
    'id': 'call',
    'type': 'function',
    'function': {'name': 'lookup', 'arguments': '{}'},
  };

  test('keeps complete calls and uses array positions for missing indexes', () {
    final delta = OpenAIDelta.fromJson({
      'tool_calls': [
        {'index': 5, 'id': 'start'},
        complete,
        {
          'index': 3,
          'id': 'other',
          'type': 'function',
          'function': complete['function'],
        },
        {
          'index': 5,
          'function': {'arguments': '{"x":'}
        },
      ],
    });
    final parts = delta.toolCallDeltas!;
    expect(parts.map((part) => part.index), [5, 1, 3, 5]);
    expect(parts.first.id, 'start');
    expect(parts.first.arguments, isNull);
    expect(parts.last.id, isNull);
    expect(parts.last.type, isNull);
    expect(parts.last.name, isNull);
    expect(parts.last.arguments, '{"x":');
    expect(delta.toolCalls!.map((call) => call.id), ['call', 'other']);
    expect(delta.toolCalls!.first.toJson(), complete);
    expect(OpenAIDelta.fromJson({}).toolCallDeltas, isNull);
  });

  test('rejects malformed tool entries and invalid indexes', () {
    for (final calls in [
      'invalid',
      [null],
      for (final index in [-1, 1.5, '0', null])
        [
          {'index': index}
        ],
      for (final field in ['id', 'type', 'function'])
        [
          {field: 1}
        ],
      for (final field in ['name', 'arguments'])
        [
          {
            'function': {field: false}
          }
        ],
    ]) {
      expect(() => OpenAIDelta.fromJson({'tool_calls': calls}),
          throwsFormatException);
    }
    expect(() => OpenAIToolCallDelta(index: -1), throwsArgumentError);
  });

  test('assembles interleaved arguments in index order with late metadata', () {
    final calls = OpenAIToolCallAccumulator()
      ..add(OpenAIToolCallDelta(index: 7, arguments: '{"x": "a'))
      ..add(OpenAIToolCallDelta(index: 2, id: 'two', arguments: ''))
      ..add(OpenAIToolCallDelta(
          index: 7, type: 'function', id: 'seven', name: 'concat'))
      ..add(OpenAIToolCallDelta(
          index: 2, id: 'two', type: 'function', name: 'noop', arguments: '{}'))
      ..add(OpenAIToolCallDelta(index: 7, name: 'concat', arguments: ' b"}'));
    final result = calls.finish();
    expect(result.map((call) => call.id), ['two', 'seven']);
    expect(result.first.function.parseArguments(), isEmpty);
    expect(result.last.type, 'function');
    expect(result.last.function.name, 'concat');
    expect(result.last.function.arguments, '{"x": "a b"}');
    expect(result.last.function.parseArguments(), {'x': 'a b'});
  });

  for (final field in ['id', 'type', 'name', 'arguments']) {
    test('missing $field cannot produce a complete call', () {
      final entry = {
        if (field != 'id') 'id': 'call',
        if (field != 'type') 'type': 'function',
        'function': {
          if (field != 'name') 'name': 'lookup',
          if (field != 'arguments') 'arguments': '{}',
        },
      };
      final delta = OpenAIDelta.fromJson({
        'tool_calls': [entry]
      });
      expect(delta.toolCalls, anyOf(isNull, isEmpty));
      final calls = OpenAIToolCallAccumulator()
        ..add(delta.toolCallDeltas!.single);
      expect(
          calls.finish,
          throwsA(isA<StateError>().having(
              (error) => error.message, 'missing field', contains(field))));
    });
  }

  test('rejects conflicting metadata at the same index', () {
    for (final conflict in [
      OpenAIToolCallDelta(index: 0, id: 'other'),
      OpenAIToolCallDelta(index: 0, type: 'other'),
      OpenAIToolCallDelta(index: 0, name: 'other'),
    ]) {
      final calls = OpenAIToolCallAccumulator()
        ..add(OpenAIToolCallDelta(
            index: 0, id: 'call', type: 'function', name: 'lookup'));
      expect(() => calls.add(conflict), throwsStateError);
    }
  });

  test('strict parsing distinguishes {} from invalid or non-object JSON', () {
    const empty = OpenAIToolCallFunction(name: 'noop', arguments: '{}');
    expect(empty.parseArguments(), <String, dynamic>{});
    const inputs = ['{"private":', '["private"]', 'null', '1', '""', ''];
    for (final input in inputs) {
      final fn = OpenAIToolCallFunction(name: 'fn', arguments: input);
      expect(
          fn.parseArguments,
          throwsA(isA<FormatException>()
              .having((e) => e.source, 'source', isNull)
              .having((e) => e.toString(), 'message',
                  isNot(contains('private')))));
      expect(fn.parsedArguments, isEmpty);
    }
  });
}
