import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

class Probe extends http.BaseClient {
  Probe(this.respond);
  final Future<http.StreamedResponse> Function(int) respond;
  final requests = <http.BaseRequest>[];
  int closes = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requests.add(request);
    return respond(requests.length);
  }

  @override
  void close() => closes++;
}

void main() {
  final chat =
      OpenAIChatRequest(model: 'm', messages: [OpenAIMessage.user('Hi')]);
  final messages = AnthropicMessagesRequest(
      model: 'm', messages: [AnthropicMessage.user('Hi')], maxTokens: 8);
  const short = Duration(milliseconds: 20);
  final network = throwsA(isA<MimoNetworkException>());
  MimoClient client(Probe probe, {int retries = 0}) {
    final result = MimoClient(
      config: MimoClientConfig(
        apiKey: 'test',
        connectTimeout: short,
        receiveTimeout: short,
        maxRetries: retries,
      ),
      httpClient: probe,
    );
    addTearDown(result.dispose);
    return result;
  }

  test('rejects negative retry counts', () {
    final retries = int.parse('-1');
    expect(
        () => MimoClient(
            config: MimoClientConfig(apiKey: 'test', maxRetries: retries)),
        throwsArgumentError);
  });

  test('injected client is closed only once by default', () async {
    final explicit = Probe((_) async => http.StreamedResponse(
        Stream.value(utf8.encode('data: [DONE]\n\n')), 200));
    final sdk = MimoClient(
        config: const MimoClientConfig(apiKey: 'test'),
        httpClient: explicit);
    await sdk.chatStream(chat).drain<void>();
    sdk.dispose();
    sdk.dispose();
    expect(explicit.closes, 1);
    expect(explicit.requests, hasLength(1));
  });

  test('internally created transport always closes exactly once', () {
    final owned = Probe((_) => throw StateError('unexpected send'));
    final sdk = http.runWithClient(
      () => MimoClient(
        config: const MimoClientConfig(apiKey: 'test'),
        closeHttpClient: false,
      ),
      () => owned,
    );
    sdk.dispose();
    sdk.dispose();
    expect(owned.closes, 1);
  });

  test('shared transport survives disposal but disposed clients cannot send',
      () async {
    final shared = Probe((_) async => http.StreamedResponse(
        Stream.value(utf8.encode('data: [DONE]\n\n')), 200));
    addTearDown(shared.close);
    final first = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: shared,
      closeHttpClient: false,
    );
    final second = MimoClient(
      config: const MimoClientConfig(apiKey: 'test'),
      httpClient: shared,
      closeHttpClient: false,
    );
    final pending = first.chatStream(chat);
    first.dispose();
    first.dispose();
    await expectLater(first.messages(messages), network);
    await expectLater(pending.drain<void>(), network);
    expect(shared.requests, isEmpty);
    await second.chatStream(chat).drain<void>();
    second.dispose();
    await expectLater(second.chat(chat), network);
    expect(shared.requests, hasLength(1));
    expect(shared.closes, 0);
  });

  test('standalone services use and close their own injected clients once',
      () async {
    const config = MimoClientConfig(apiKey: 'test');
    final first = Probe((_) async => http.StreamedResponse(
        Stream.value(utf8.encode('data: [DONE]\n\n')), 200));
    final second = Probe((_) async => http.StreamedResponse(
        Stream.value(utf8.encode('data: {"type":"message_stop"}\n\n')), 200));
    final openai = OpenAIService(config: config, client: first);
    final anthropic = AnthropicService(config: config, client: second);
    await openai.chatStream(chat).drain<void>();
    openai.dispose();
    openai.dispose();
    expect(first.requests.single.url.path, '/v1/chat/completions');
    expect(first.closes, 1);
    expect(second.closes, 0);
    await anthropic.messagesStream(messages).drain<void>();
    anthropic.dispose();
    anthropic.dispose();
    expect(second.requests.single.url.path, '/anthropic/v1/messages');
    expect(second.closes, 1);
  });

  test('header timeout cancels late response without replay', () async {
    final headers = Completer<http.StreamedResponse>();
    final cancelled = Completer<void>();
    final body = StreamController<List<int>>(onCancel: cancelled.complete);
    final probe = Probe((_) => headers.future);
    await expectLater(client(probe, retries: 1).chat(chat), network);
    headers.complete(http.StreamedResponse(body.stream, 200));
    await cancelled.future;
    expect(probe.requests, hasLength(1));
  });

  for (final status in [200, 401]) {
    test('idle Anthropic body $status times out and cancels', () async {
      final body = StreamController<List<int>>();
      final probe =
          Probe((_) async => http.StreamedResponse(body.stream, status));
      await expectLater(client(probe).messages(messages), network);
      expect(body.hasListener, isFalse);
    });
  }

  test('idle SSE terminates without replay after a chunk', () async {
    final body = StreamController<List<int>>()
      ..add(utf8.encode('data: {"type":"message_stop"}\n\n'));
    final probe = Probe((_) async => http.StreamedResponse(body.stream, 200));
    await expectLater(
        client(probe, retries: 1).messagesStream(messages),
        emitsInOrder([
          isA<AnthropicMessageStopEvent>(),
          emitsError(isA<MimoNetworkException>()),
          emitsDone
        ]));
    expect(body.hasListener, isFalse);
    expect(probe.requests, hasLength(1));
  });

  test('cancel and pause propagate through SSE', () async {
    final listening = Completer<void>();
    final body = StreamController<List<int>>(onListen: listening.complete);
    final probe = Probe((_) async => http.StreamedResponse(body.stream, 200));
    final sub = client(probe).chatStream(chat).listen((_) {});
    await listening.future;
    sub.pause();
    expect(body.isPaused, isTrue);
    sub.resume();
    await sub.cancel();
    expect(body.hasListener, isFalse);
  });

  test('DONE stops reading an open source and discards subsequent data',
      () async {
    final body = StreamController<List<int>>()
      ..add(utf8.encode('data: [DONE]\n\ndata: bad\n\n'));
    final probe = Probe((_) async => http.StreamedResponse(body.stream, 200));
    expect(await client(probe).chatStream(chat).toList(), isEmpty);
    expect(body.hasListener, isFalse);
  });

  test('retries transient status with a fresh request and cancels old body',
      () async {
    final old = StreamController<List<int>>();
    final probe = Probe((i) async => i == 1
        ? http.StreamedResponse(old.stream, 503)
        : http.StreamedResponse(
            Stream.value(utf8.encode('data: [DONE]\n\n')), 200));
    await client(probe, retries: 1).chatStream(chat).drain<void>();
    expect(old.hasListener, isFalse);
    expect(probe.requests, hasLength(2));
    expect(probe.requests.first, isNot(same(probe.requests.last)));
  });

  for (final retries in [0, 1]) {
    test('429 retry limit $retries preserves typed final error', () async {
      final probe = Probe((_) async => http.StreamedResponse(
          const Stream.empty(), 429,
          headers: {'retry-after': '4'}));
      await expectLater(
          client(probe, retries: retries).messages(messages),
          throwsA(isA<MimoRateLimitException>().having(
              (e) => e.retryAfter, 'retryAfter', const Duration(seconds: 4))));
      expect(probe.requests, hasLength(retries + 1));
    });
  }

  test('stream client errors map without replay', () async {
    final probe = Probe((_) async => http.StreamedResponse(
        Stream.error(http.ClientException('disconnected')), 200));
    await expectLater(
        client(probe, retries: 2).chatStream(chat).toList(), network);
    expect(probe.requests, hasLength(1));
  });
}
