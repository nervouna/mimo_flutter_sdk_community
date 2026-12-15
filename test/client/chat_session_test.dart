import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

const _metadata = {'id': 'chat', 'model': 'model', 'created': 0};
const _tool = {
  'id': 'call',
  'type': 'function',
  'function': {'name': 'lookup', 'arguments': '{}'},
};

String _reply(Object? text, {String? reasoning, String? finish = 'stop'}) =>
    jsonEncode({
      ..._metadata,
      'object': 'chat.completion',
      'choices': [
        {
          'index': 1,
          'message': {'role': 'assistant', 'content': 'other'},
          'finish_reason': 'stop',
        },
        {
          'index': 0,
          'message': {
            'role': 'assistant',
            'content': text,
            if (reasoning != null) 'reasoning_content': reasoning,
            if (finish == 'tool_calls') 'tool_calls': [_tool],
          },
          'finish_reason': finish,
        },
      ],
    });

String _event(Map<String, dynamic> delta,
    {int index = 0, String? finish, String id = 'chat'}) {
  final chunk = {
    ..._metadata,
    'id': id,
    'object': 'chat.completion.chunk',
    'choices': [
      {'index': index, 'delta': delta, 'finish_reason': finish},
    ],
  };
  return 'data: ${jsonEncode(chunk)}\n\n';
}

const _done = 'data: [DONE]\n\n';

class _FailingClient extends MimoClient {
  _FailingClient(http.Client transport)
      : super(
          config: const MimoClientConfig(apiKey: 'test'),
          httpClient: transport,
        );

  final error = StateError('upstream');
  bool fail = true;

  @override
  Future<OpenAIChatResponse> chat(OpenAIChatRequest request) {
    if (fail) throw error;
    return super.chat(request);
  }

  @override
  Stream<OpenAIChunk> chatStream(OpenAIChatRequest request) {
    if (fail) throw error;
    return super.chatStream(request);
  }
}

void main() {
  late MimoClient client;
  late MockClient transport;
  late List<Map<String, dynamic>> requests;
  late Future<http.StreamedResponse> Function() respond;

  void body(String data) {
    respond =
        () async => http.StreamedResponse(Stream.value(utf8.encode(data)), 200);
  }

  final invalid = isA<MimoInvalidResponseException>()
      .having((e) => e.details, 'details', isNull)
      .having((e) => e.message, 'message', isNot(contains('private')));

  setUp(() {
    requests = [];
    body(_reply('ok'));
    transport = MockClient.streaming((request, bytes) async {
      expect(request.url.path, '/v1/chat/completions');
      requests
          .add(jsonDecode(await bytes.bytesToString()) as Map<String, dynamic>);
      return respond();
    });
    client = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: transport,
    );
  });
  tearDown(() => client.dispose());

  test('both methods send choice zero history and separate reasoning',
      () async {
    final ChatSession session = client.startChat(
      model: 'custom/v3',
      system: 'brief',
      temperature: 0.2,
      maxCompletionTokens: 80,
    );
    body(_reply('one', reasoning: 'first'));
    final OpenAIChatResponse response = await session.sendMessage(' a ');
    expect(response.text, 'one');
    expect(response.choices, hasLength(2));

    body(_event({'content': 'other'}, index: 1, finish: 'stop') +
        _event({'reasoning_content': 'sec'}) +
        _event({'reasoning_content': 'ond', 'content': 't'}) +
        _event({'content': 'wo'}, finish: 'stop') +
        _done);
    final Stream<String> stream = session.sendMessageStream('b');
    expect(stream.isBroadcast, isFalse);
    expect(await stream.toList(), ['t', 'wo']);
    expect(() => stream.listen(null), throwsStateError);

    final List<OpenAIMessage> snapshot = session.history;
    expect(snapshot.clear, throwsUnsupportedError);
    body(_reply('three'));
    await session.sendMessage('c');
    expect(snapshot, hasLength(4));
    const messages = [
      {'role': 'system', 'content': 'brief'},
      {'role': 'user', 'content': ' a '},
      {'role': 'assistant', 'content': 'one', 'reasoning_content': 'first'},
      {'role': 'user', 'content': 'b'},
      {'role': 'assistant', 'content': 'two', 'reasoning_content': 'second'},
      {'role': 'user', 'content': 'c'},
    ];
    for (var i = 0; i < 3; i++) {
      expect(requests[i], {
        'model': 'custom/v3',
        'temperature': 0.2,
        'max_completion_tokens': 80,
        'stream': i == 1,
        'messages': messages.take(2 + 2 * i).toList(),
      });
    }
    session.clear();
    expect(session.history, isEmpty);
    expect(snapshot.map((m) => m.toJson()), messages.sublist(1, 5));
  });

  test('isolates concurrent sessions and rejects mutations during a send',
      () async {
    final first = client.startChat(system: 'first', maxCompletionTokens: 9);
    final second = client.startChat();
    final pending = first.sendMessage('a');
    final parallel = second.sendMessage('b');
    expect(first.history, isEmpty);
    expect(first.clear, throwsStateError);
    expect(() => first.restoreHistory([]), throwsStateError);
    expect(() => first.sendMessageStream('overlap'), throwsStateError);
    await expectLater(first.sendMessage('overlap'), throwsStateError);
    await Future.wait([pending, parallel]);
    expect(requests.last, {
      'model': 'mimo-v2.6-flash',
      'messages': [
        {'role': 'user', 'content': 'b'}
      ],
      'stream': false,
    });
    first.clear();
    await first.sendMessage('again');
    expect(requests.last['max_completion_tokens'], 9);
    expect(requests.last['messages'], [
      {'role': 'system', 'content': 'first'},
      {'role': 'user', 'content': 'again'},
    ]);
    expect(second.history.first.content, 'b');
    client.dispose();
    await expectLater(
        second.sendMessage('c'), throwsA(isA<MimoNetworkException>()));
    expect(second.history, hasLength(2));
  });

  test('rejects blank inputs and nonpositive limits before HTTP', () async {
    expect(() => client.startChat(model: '  '), throwsArgumentError);
    for (final value in [0, -1]) {
      expect(
          () => client.startChat(maxHistoryTurns: value), throwsArgumentError);
      expect(() => client.startChat(maxCompletionTokens: value),
          throwsArgumentError);
    }
    final session = client.startChat();
    await expectLater(session.sendMessage(' \n'), throwsArgumentError);
    expect(() => session.sendMessageStream('\t'), throwsArgumentError);
    expect(requests, isEmpty);
  });

  test('a late listener cannot interrupt or unlock another turn', () async {
    final session = client.startChat();
    final early = session.sendMessageStream('early');
    final pending = Completer<http.StreamedResponse>();
    respond = () => pending.future;
    final active = session.sendMessage('active');
    await expectLater(early.toList(), throwsStateError);
    expect(session.clear, throwsStateError);
    pending.complete(http.StreamedResponse(
        Stream.value(utf8.encode(_reply('answer'))), 200));
    await active;
    expect(requests, hasLength(1));
    expect(session.history.first.content, 'active');
  });

  test('round-trips independent JSON snapshots and trims whole pairs',
      () async {
    final original = client.startChat(system: 'private');
    await original.sendMessage('old');
    body(_reply('answer', reasoning: 'thought'));
    await original.sendMessage('keep');
    final exported = original.exportHistory();
    final session = client.startChat(maxHistoryTurns: 1);
    final decoded = jsonDecode(jsonEncode(exported));
    session.restoreHistory(decoded);
    decoded[2]['content'] = 'changed';
    exported.last['content'] = 'changed';
    expect(original.history.last.content, 'answer');
    expect(session.exportHistory(), [
      {'role': 'user', 'content': 'keep'},
      {
        'role': 'assistant',
        'content': 'answer',
        'reasoning_content': 'thought'
      },
    ]);
    final retained = session.exportHistory();
    await session.sendMessage('new');
    expect(requests.last['messages'], [
      ...retained,
      {'role': 'user', 'content': 'new'},
    ]);
    expect(session.history.map((m) => m.content), ['new', 'answer']);
    body(_event({'content': 'last'}, finish: 'stop'));
    await session.sendMessageStream('stream').drain<void>();
    expect(session.history.map((m) => m.content), ['stream', 'last']);
    session.restoreHistory([]);
    expect(session.history, isEmpty);
  });

  test('validates every restored pair before changing bounded history',
      () async {
    final session = client.startChat(maxHistoryTurns: 1);
    await session.sendMessage('original');
    final before = session.exportHistory();
    const user = {'role': 'user', 'content': 'q'};
    const assistant = {'role': 'assistant', 'content': 'a'};
    for (final bad in [
      [user],
      [assistant, user],
      [user, user],
      [user, null],
      [user, assistant, user],
      [
        {'role': 'system', 'content': 'prompt'},
        assistant,
        user,
        assistant,
      ],
      [
        {...user, 'content': 1},
        assistant
      ],
      [
        user,
        {...assistant, 'content': []}
      ],
      [
        user,
        {...assistant, 'content': ' '}
      ],
      [
        user,
        {...assistant, 'reasoning_content': false}
      ],
    ]) {
      expect(() => session.restoreHistory(bad), throwsArgumentError);
      expect(session.exportHistory(), before);
    }
  });

  test('rejects missing text, tool-only, truncated and malformed replies',
      () async {
    final session = client.startChat();
    await session.sendMessage('original');
    final before = session.exportHistory();
    for (final data in [
      'private{',
      _reply(null, reasoning: 'only'),
      _reply(' '),
      _reply(null, finish: 'tool_calls'),
      _reply('part', finish: 'length'),
      _reply('part', finish: null),
    ]) {
      body(data);
      await expectLater(session.sendMessage('bad'), throwsA(invalid));
      expect(session.exportHistory(), before);
    }
    for (final data in [
      _done,
      'data: private{\n\n',
      _event({'content': 'partial'}),
      _event({'content': 'part'}, finish: 'length'),
      _event({'content': 'other'}, index: 1, finish: 'stop'),
      _event({'reasoning_content': 'only'}, finish: 'stop'),
      _event({
        'tool_calls': [_tool]
      }, finish: 'tool_calls'),
      _event({'content': 'partial'}) +
          _event({}, id: 'private', finish: 'stop'),
      _event({
        'audio': {'data': '!private'}
      }),
      "${_event({'content': 'answer'}, finish: 'stop')}data: private{\n\n",
    ]) {
      body(data);
      await expectLater(
          session.sendMessageStream('bad').toList(), throwsA(invalid));
      expect(session.exportHistory(), before);
    }
    body(_reply('recovered'));
    expect((await session.sendMessage('retry')).text, 'recovered');
  });

  test('preserves network and upstream errors and releases the turn', () async {
    final session = client.startChat();
    for (final error in [
      http.ClientException('offline'),
      const FormatException('upstream'),
      StateError('upstream'),
    ]) {
      final expected = error is http.ClientException
          ? isA<MimoNetworkException>()
          : same(error);
      respond = () async => http.StreamedResponse(Stream.error(error), 200);
      await expectLater(session.sendMessage('a'), throwsA(expected));
      await expectLater(
          session.sendMessageStream('b').toList(), throwsA(expected));
      expect(session.history, isEmpty);
    }
    body(_reply('ok'));
    await session.sendMessage('retry');
  });

  test('synchronous client failures leave the session reusable', () async {
    final failing = _FailingClient(transport);
    addTearDown(failing.dispose);
    final session = failing.startChat();
    await expectLater(session.sendMessage('a'), throwsA(same(failing.error)));
    await expectLater(
        session.sendMessageStream('b').toList(), throwsA(same(failing.error)));
    expect(session.history, isEmpty);
    failing.fail = false;
    await session.sendMessage('retry');
  });

  test('cancels before delayed headers and discards the late body', () async {
    final started = Completer<void>();
    final headers = Completer<http.StreamedResponse>();
    final cancelled = Completer<void>();
    final lateBody = StreamController<List<int>>(onCancel: cancelled.complete);
    addTearDown(lateBody.close);
    respond = () {
      started.complete();
      return headers.future;
    };
    final session = client.startChat();
    final sub = session.sendMessageStream('pending').listen(null);
    await started.future;
    await sub.cancel();
    body(_reply('ok'));
    await session.sendMessage('next');
    headers.complete(http.StreamedResponse(lateBody.stream, 200));
    await cancelled.future;
    expect(session.history.map((m) => m.content), ['next', 'ok']);
  });

  test('releases a cancelled turn before delayed source cleanup', () async {
    final listening = Completer<void>();
    final cleanup = Completer<void>();
    final source = StreamController<List<int>>(
      onListen: listening.complete,
      onCancel: () => cleanup.future,
    );
    addTearDown(source.close);
    respond = () async => http.StreamedResponse(source.stream, 200);
    final session = client.startChat();
    final sub = session.sendMessageStream('pending').listen(null);
    await listening.future;
    final cancelled = sub.cancel();
    expect(source.hasListener, isFalse);
    body(_reply('ok'));
    try {
      await session.sendMessage('next');
    } finally {
      cleanup.complete();
      await cancelled;
    }
    expect(session.history.map((m) => m.content), ['next', 'ok']);
  });

  for (final action in ['cancel idle', 'break', 'cancel paused', 'resume']) {
    test('streams immediately and handles $action before committing', () async {
      final listening = Completer<void>();
      final source = StreamController<List<int>>(onListen: listening.complete);
      addTearDown(source.close);
      respond = () async => http.StreamedResponse(source.stream, 200);
      final session = client.startChat();
      final stream = session.sendMessageStream('pending');
      final first = utf8.encode(_event({'content': 'a'}));
      final last =
          utf8.encode(_event({'content': 'b'}, finish: 'stop') + _done);
      if (action == 'break') {
        source.add(first);
        await for (final part in stream) {
          expect(part, 'a');
          break;
        }
      } else {
        final received = <String>[];
        final ready = Completer<void>();
        final done = Completer<void>();
        late StreamSubscription<String> sub;
        sub = stream.listen((part) {
          received.add(part);
          if (received.length == 1) {
            sub.pause();
            ready.complete();
          }
        }, onDone: done.complete);
        await listening.future;
        if (action != 'cancel idle') {
          source.add(first);
          await ready.future;
          expect(source.isPaused, isTrue);
          source.add(last);
          await Future<void>.delayed(Duration.zero);
          expect(received, ['a']);
        }
        expect(session.history, isEmpty);
        expect(session.clear, throwsStateError);
        expect(() => session.restoreHistory([]), throwsStateError);
        expect(() => session.sendMessageStream('other'), throwsStateError);
        await expectLater(session.sendMessage('other'), throwsStateError);
        if (action == 'resume') {
          sub.resume();
          await done.future;
          expect(received, ['a', 'b']);
          expect(session.history.last.content, 'ab');
          return;
        }
        await sub.cancel();
      }
      expect(source.hasListener, isFalse);
      expect(session.history, isEmpty);
      body(_reply('ok'));
      await session.sendMessage('next');
      expect(session.history.map((m) => m.content), ['next', 'ok']);
    });
  }

  test('breaking on a final delta in the same frame still aborts', () async {
    body(_event({'content': 'a'}, finish: 'stop') + _done);
    final session = client.startChat();
    await for (final text in session.sendMessageStream('pending')) {
      expect(text, 'a');
      break;
    }
    expect(session.history, isEmpty);
    await session.sendMessageStream('next').drain<void>();
    expect(session.history.first.content, 'next');
  });
}
