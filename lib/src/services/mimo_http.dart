import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../client/client_config.dart';
import '../errors/error_mapper.dart';
import '../errors/mimo_exception.dart';
import '../models/common.dart';

/// Shared lifecycle for JSON requests and incremental SSE responses.
class MimoHttp {
  factory MimoHttp({
    required MimoClientConfig config,
    http.Client? client,
    bool closeHttpClient = true,
  }) {
    if (config.maxRetries < 0) {
      throw ArgumentError.value(config.maxRetries, 'maxRetries');
    }
    final injected = client ?? config.httpClient;
    return MimoHttp._(
      config,
      injected ?? http.Client(),
      injected == null || closeHttpClient,
    );
  }

  MimoHttp._(this._config, this._client, this._closeHttpClient);
  final bool _closeHttpClient;
  final MimoClientConfig _config;
  final http.Client _client;
  final _pendingRetries = <void Function()>{};
  bool _closed = false;

  Future<http.Response> post(
    String path,
    Map<String, dynamic> body, {
    MimoApiFormat format = MimoApiFormat.openai,
    bool redactErrors = false,
  }) async {
    late http.StreamedResponse headers;
    final bytes = await http.ByteStream(_exchange(path, body, format,
        redactErrors: redactErrors, onHeaders: (r) => headers = r)).toBytes();
    return http.Response.bytes(bytes, headers.statusCode,
        headers: headers.headers);
  }

  Stream<List<int>> stream(
    String path,
    Map<String, dynamic> body, {
    MimoApiFormat format = MimoApiFormat.openai,
  }) =>
      _exchange(path, body, format);

  static Future<void> _discard(http.StreamedResponse response) =>
      response.stream.listen(null).cancel();

  Future<http.StreamedResponse> _send(http.Request request) {
    // http 1.0 cannot abort an in-flight send. Release its body if it arrives
    // after the caller has already received the timeout.
    var expired = false;
    return _client.send(request).then((response) {
      if (expired) _discard(response).ignore();
      return response;
    }).timeout(_config.connectTimeout, onTimeout: () {
      expired = true;
      throw TimeoutException('Waiting for headers');
    });
  }

  Stream<List<int>> _exchange(
    String path,
    Map<String, dynamic> body,
    MimoApiFormat format, {
    bool redactErrors = false,
    void Function(http.StreamedResponse)? onHeaders,
  }) {
    late StreamController<List<int>> output;
    StreamSubscription<List<int>>? subscription;
    var cancelled = false;
    void Function()? cancelRetry;
    var attempt = 0;
    int? status;

    void report(MimoDiagnosticKind kind,
        {MimoTimeoutPhase? phase, Duration? delay}) {
      final callback = _config.onDiagnostic;
      if (callback == null || cancelled) return;
      const routes = {
        '/v1/chat/completions',
        '/v1/responses',
        '/anthropic/v1/messages',
      };
      final event = MimoDiagnostic(
        kind: kind,
        route: routes.contains(path) ? path : 'unknown',
        attempt: attempt,
        statusCode: status,
        phase: phase,
        delay: delay,
      );
      Future<void>.sync(() => callback(event)).ignore();
    }

    Future<void> backoff(Duration delay) {
      final done = Completer<void>();
      late final Timer timer;
      void finish() {
        timer.cancel();
        _pendingRetries.remove(finish);
        cancelRetry = null;
        done.complete();
      }

      timer = Timer(delay, finish);
      cancelRetry = finish;
      _pendingRetries.add(finish);
      report(MimoDiagnosticKind.retry, delay: delay);
      return done.future;
    }

    void fail(Object error, StackTrace stack) {
      if (cancelled || output.isClosed) return;
      if (error is TimeoutException) {
        final phase =
            status == null ? MimoTimeoutPhase.headers : MimoTimeoutPhase.body;
        report(MimoDiagnosticKind.timeout, phase: phase);
        error = MimoNetworkException('Request timed out.', phase: phase);
      } else if (error is http.ClientException) {
        error = redactErrors
            ? const MimoNetworkException('Transcription request failed.')
            : ErrorMapper.fromClientException(error);
      }
      output.addError(error, stack);
      output.close();
    }

    Future<void> start() async {
      final uri = Uri.parse('${_config.baseUrl}$path');
      final encoded = utf8.encode(jsonEncode(body));
      while (!cancelled) {
        if (_closed) throw const MimoNetworkException('Client closed.');
        final request = http.Request('POST', uri)
          ..headers.addAll(_config.buildHeaders(format: format))
          ..bodyBytes = encoded;
        attempt++;
        status = null;
        report(MimoDiagnosticKind.attempt);
        if (cancelled) return;
        if (_closed) throw const MimoNetworkException('Client closed.');
        final response = await _send(request);
        status = response.statusCode;
        report(MimoDiagnosticKind.status);
        if (cancelled || _closed) {
          await _discard(response);
          if (!cancelled) throw const MimoNetworkException('Client closed.');
          return;
        }
        if (attempt <= _config.maxRetries &&
            MimoException.retryableStatusCodes.contains(status)) {
          final delay =
              ErrorMapper.retryAfter(response.headers, forRetry: true) ??
                  Duration(milliseconds: 100 << min(attempt - 1, 4));
          if (delay <= const Duration(seconds: 60)) {
            await _discard(response);
            if (!cancelled && !_closed) await backoff(delay);
            continue;
          }
        }
        onHeaders?.call(response);
        final errorBytes = <int>[];
        subscription =
            response.stream.timeout(_config.receiveTimeout, onTimeout: (sink) {
          sink.addError(TimeoutException('Waiting for body'));
          sink.close();
        }).listen(
                (bytes) {
                  if (status == 200) {
                    output.add(bytes);
                  } else if (!redactErrors) {
                    errorBytes.addAll(bytes);
                  }
                },
                onError: fail,
                cancelOnError: true,
                onDone: () {
                  if (status != 200) {
                    final failure = http.Response.bytes(
                        redactErrors
                            ? utf8.encode('Transcription failed.')
                            : errorBytes,
                        response.statusCode,
                        headers: response.headers);
                    output.addError(ErrorMapper.fromResponse(failure));
                  }
                  output.close();
                });
        if (output.isPaused) subscription!.pause();
        return;
      }
    }

    output = StreamController<List<int>>(
      sync: true,
      onListen: () => start().catchError(fail),
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () {
        cancelled = true;
        cancelRetry?.call();
        return subscription?.cancel();
      },
    );
    return output.stream;
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    for (final cancel in _pendingRetries.toList()) {
      cancel();
    }
    if (_closeHttpClient) _client.close();
  }
}
