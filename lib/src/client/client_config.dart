import 'dart:async';

import 'package:http/http.dart' as http;

import '../errors/mimo_exception.dart';
import '../models/common.dart';

/// A send, receipt of response headers, scheduled retry, or timeout.
enum MimoDiagnosticKind { attempt, status, retry, timeout }

/// Request progress without URLs, headers, identifiers, or payloads.
class MimoDiagnostic {
  const MimoDiagnostic({
    required this.kind,
    required this.route,
    required this.attempt,
    this.statusCode,
    this.phase,
    this.delay,
  });

  final MimoDiagnosticKind kind;

  /// Fixed SDK endpoint path, or `unknown` for any other path.
  final String route;

  /// One-based send number. A retry describes the attempt that just failed.
  final int attempt;

  /// HTTP status once headers have arrived, including on body timeouts.
  final int? statusCode;

  /// Which wait expired, only for [MimoDiagnosticKind.timeout].
  final MimoTimeoutPhase? phase;

  /// Scheduled wait before the next attempt, only for [MimoDiagnosticKind.retry].
  final Duration? delay;
}

/// Configuration for [MimoClient].
class MimoClientConfig {
  const MimoClientConfig({
    required this.apiKey,
    this.baseUrl = 'https://api.xiaomimimo.com',
    this.defaultFormat = MimoApiFormat.openai,
    this.connectTimeout = const Duration(seconds: 30),
    this.receiveTimeout = const Duration(seconds: 120),
    this.maxRetries = 0,
    this.headers = const {},
    @Deprecated('Pass httpClient directly to MimoClient instead.')
    this.httpClient,
    this.onDiagnostic,
  });

  /// MiMo API key.
  final String apiKey;

  /// Base URL for the MiMo API.
  final String baseUrl;

  /// Default API format when none is specified.
  final MimoApiFormat defaultFormat;

  /// Maximum wait for response headers.
  final Duration connectTimeout;

  /// Maximum idle interval between response body chunks.
  final Duration receiveTimeout;

  /// Extra attempts on HTTP 429, 502, 503 or 504. Must be nonnegative.
  ///
  /// Defaults to zero. Before delivering output, the client honors Retry-After
  /// seconds or HTTP dates up to 60 seconds. Longer delays surface the error.
  /// Missing or invalid hints use exponential backoff from 100 ms to 1600 ms.
  final int maxRetries;

  /// Optional observer called in order for each attempt, received status,
  /// scheduled retry and timeout. No headers, URLs or request or response
  /// data are sent. Returned futures are not awaited and errors are ignored.
  final FutureOr<void> Function(MimoDiagnostic event)? onDiagnostic;

  /// Additional headers to include in every request.
  final Map<String, String> headers;

  /// Legacy fallback when no HTTP client is passed to `MimoClient`.
  @Deprecated('Pass httpClient directly to MimoClient instead.')
  final http.Client? httpClient;

  /// Build the base headers for a given API format.
  Map<String, String> buildHeaders({MimoApiFormat? format}) {
    final f = format ?? defaultFormat;
    return {
      'Content-Type': 'application/json',
      if (f == MimoApiFormat.openai) ...{
        'api-key': apiKey,
        'Authorization': 'Bearer $apiKey',
      } else ...{
        'x-api-key': apiKey,
        'Authorization': 'Bearer $apiKey',
        'anthropic-version': '2023-06-01',
      },
      ...headers,
    };
  }
}
