import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:mimo_flutter_sdk_community/src/services/mimo_http.dart';
import 'package:test/test.dart';

const _route = '/v1/responses';
const _input = {'input': 'private-input'};

String _httpDate(DateTime utc) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  final iso = utc.toIso8601String();
  return '${days[utc.weekday - 1]}, ${iso.substring(8, 10)} '
      '${months[utc.month - 1]} ${utc.year} ${iso.substring(11, 19)} GMT';
}

void main() {
  late List<MimoDiagnostic> events;
  late int attempts;
  setUp(() {
    events = [];
    attempts = 0;
  });

  MimoHttp transport(
    Future<http.StreamedResponse> Function(int) send, {
    int retries = 0,
    FutureOr<void> Function(MimoDiagnostic)? callback,
  }) {
    final client = MimoHttp(
      config: MimoClientConfig(
        apiKey: 'private-key',
        baseUrl: 'https://example.invalid/private-path',
        headers: const {'custom': 'private-header'},
        connectTimeout: const Duration(milliseconds: 50),
        receiveTimeout: const Duration(milliseconds: 50),
        maxRetries: retries,
        onDiagnostic: callback ?? events.add,
        httpClient: MockClient.streaming((_, __) => send(++attempts)),
      ),
    );
    addTearDown(client.dispose);
    return client;
  }

  http.StreamedResponse response(int status, {String? hint, String? body}) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(body ?? 'private-output')),
        status,
        headers: {
          if (hint != null) 'Retry-After': hint,
          'X-Request-Id': 'private-id',
        },
      );

  test('429 waits for Retry-After and reports only fixed route and timing',
      () async {
    final client = transport(
        (n) async => n == 1 ? response(429, hint: '1') : response(200),
        retries: 1);
    final watch = Stopwatch()..start();
    expect((await client.post(_route, _input)).body, 'private-output');
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(990));
    expect(events.map((e) => (e.kind, e.attempt, e.statusCode, e.delay)), [
      (MimoDiagnosticKind.attempt, 1, null, null),
      (MimoDiagnosticKind.status, 1, 429, null),
      (MimoDiagnosticKind.retry, 1, 429, const Duration(seconds: 1)),
      (MimoDiagnosticKind.attempt, 2, null, null),
      (MimoDiagnosticKind.status, 2, 200, null),
    ]);
    expect(events.map((e) => e.route), everyElement(_route));
    expect(events.toString(), isNot(contains('private-')));
  });

  test('zero is valid and exhausted retries preserve the final hint', () async {
    final client = transport(
        (n) async => response(429, hint: n == 1 ? '0' : '5'),
        retries: 1);
    await expectLater(
        client.post(_route, _input),
        throwsA(isA<MimoRateLimitException>()
            .having((e) => e.retryAfter, 'delay', const Duration(seconds: 5))));
    expect(attempts, 2);
    expect(events.singleWhere((e) => e.delay != null).delay, Duration.zero);
  });

  test('invalid dates and negative seconds fall back to exponential delays',
      () async {
    const hints = ['Sun, 31 Feb 2099 12:00:00 GMT', '-1', 'bad date'];
    final client = transport(
        (n) async => n <= hints.length
            ? response(502, hint: hints[n - 1])
            : response(200),
        retries: 3);
    await client.post(_route, _input);
    expect(events.map((e) => e.delay?.inMilliseconds).whereType<int>(),
        [100, 200, 400]);
  });

  test('future HTTP dates over 60s surface the server error', () async {
    final hint = _httpDate(DateTime.now().toUtc().add(const Duration(days: 1)));
    final client =
        transport((_) async => response(503, hint: hint), retries: 1);
    await expectLater(
        client.post(_route, _input),
        throwsA(isA<MimoServerException>().having(
            (e) => e.retryAfter?.inSeconds,
            'delay',
            inInclusiveRange(86390, 86400))));
    expect(attempts, 1);
  });

  for (final hint in ['61', '18446744073709551616']) {
    test('429 with $hint seconds never retries early', () async {
      final client =
          transport((_) async => response(429, hint: hint), retries: 1);
      await expectLater(
          client.post(_route, _input),
          throwsA(isA<MimoRateLimitException>().having(
              (e) => e.retryAfter?.inSeconds, 'delay', greaterThan(60))));
      expect(attempts, 1);
    });
  }

  for (final dispose in [false, true]) {
    test('${dispose ? 'dispose' : 'cancel'} releases the 60s backoff timer',
        () async {
      const delay = Duration(seconds: 60);
      final waiting = Completer<Timer>();
      final client =
          transport((_) async => response(504, hint: '60'), retries: 1);
      await runZoned(() async {
        final stream = client.stream(_route, _input);
        final sub = stream.listen(null);
        final done = dispose
            ? expectLater(
                sub.asFuture<void>(), throwsA(isA<MimoNetworkException>()))
            : null;
        final timer = await waiting.future.timeout(const Duration(seconds: 2));
        expect(timer.isActive, isTrue);
        if (dispose) {
          client.dispose();
          await done;
        } else {
          await sub.cancel();
        }
        expect(timer.isActive, isFalse);
        expect(attempts, 1);
      }, zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          final timer = parent.createTimer(zone, duration, callback);
          if (duration == delay) waiting.complete(timer);
          return timer;
        },
      ));
    });
  }

  for (final phase in MimoTimeoutPhase.values) {
    test('typed ${phase.name} timeout without replay', () async {
      final body = StreamController<List<int>>()..add([1]);
      final client = transport(
          (_) => phase == MimoTimeoutPhase.headers
              ? Completer<http.StreamedResponse>().future
              : Future.value(http.StreamedResponse(body.stream, 200)),
          retries: 2);
      await expectLater(
          client.stream(_route, _input),
          emitsInOrder([
            if (phase == MimoTimeoutPhase.body) [1],
            emitsError(isA<MimoNetworkException>()
                .having((e) => e.phase, 'phase', phase)
                .having((e) => e.isRetryable, 'retryable', false)),
            emitsDone,
          ]));
      expect(attempts, 1);
      expect(events.last.kind, MimoDiagnosticKind.timeout);
      expect(events.last.phase, phase);
      expect(
          events.last.statusCode, phase == MimoTimeoutPhase.body ? 200 : null);
    });
  }

  test('callback failures cannot change success or leak arbitrary paths',
      () async {
    final client = transport((_) async => response(200), callback: (event) {
      events.add(event);
      if (event.kind == MimoDiagnosticKind.attempt) throw StateError('sync');
      return Future<void>.error(StateError('async'));
    });
    await client.post('/private-route?q=private-query', _input);
    expect(events.map((e) => e.route), ['unknown', 'unknown']);
  });

  test('only transient HTTP statuses are retryable, independent of budget', () {
    for (final code in [400, 401, 408, 429, 500, 502, 503, 504, 505]) {
      expect(MimoException('error', statusCode: code).isRetryable,
          [429, 502, 503, 504].contains(code));
    }
    expect(const MimoClientConfig(apiKey: 'test').maxRetries, 0);
  });

  for (final (status, code) in [(401, 'bad'), (400, 42), (503, true)]) {
    test('HTTP $status decodes UTF-8 and retains only scalar error metadata',
        () async {
      final client = transport((_) async => response(status,
          body: '{"error":{"message":"请求失败","code":${jsonEncode(code)}}}'));
      await expectLater(
          client.post(_route, _input),
          throwsA(isA<MimoException>()
              .having((e) => e.message, 'message', '请求失败')
              .having((e) => e.requestId, 'request ID', 'private-id')
              .having((e) => e.errorCode, 'code', code is bool ? null : code)
              .having((e) => e.details, 'details', isNull)));
      expect(attempts, 1);
    });
  }

  test('ASR redaction drops body metadata and preserves retry information',
      () async {
    final client = transport((_) async => response(429,
        hint: '3',
        body: '{"error":{"message":"private-output","code":"private-input"}}'));
    await expectLater(
        client.post('/v1/chat/completions', _input, redactErrors: true),
        throwsA(isA<MimoRateLimitException>()
            .having((e) => e.message, 'message', 'Speech request failed.')
            .having((e) => e.errorCode, 'code', isNull)
            .having((e) => e.details, 'details', isNull)
            .having((e) => e.retryAfter, 'hint', const Duration(seconds: 3))));
    expect(events.toString(), isNot(contains('private-')));
  });
}
