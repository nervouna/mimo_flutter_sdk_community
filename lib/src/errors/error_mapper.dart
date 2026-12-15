import 'dart:convert';

import 'package:http/http.dart' as http;

import 'mimo_exception.dart';

/// Maps HTTP errors to typed [MimoException] instances.
class ErrorMapper {
  /// Extract only the message, scalar code and selected response headers.
  static MimoException fromResponse(http.Response response) {
    final statusCode = response.statusCode;
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    final (message, code) = _extractError(body);
    final requestId = _header(response.headers, 'x-request-id');
    final delay = retryAfter(response.headers);

    switch (statusCode) {
      case 401:
        return MimoAuthenticationException(message,
            requestId: requestId, errorCode: code, retryAfter: delay);
      case 429:
        return MimoRateLimitException(message,
            requestId: requestId, errorCode: code, retryAfter: delay);
      case >= 500:
        return MimoServerException(message,
            statusCode: statusCode,
            requestId: requestId,
            errorCode: code,
            retryAfter: delay);
      default:
        return MimoApiException(message,
            statusCode: statusCode,
            requestId: requestId,
            errorCode: code,
            retryAfter: delay);
    }
  }

  /// Drop provider payloads and malformed fields while preserving failure
  /// types, request identifiers, timeout phases and retry hints.
  static MimoException forToolChat(MimoException error) {
    const message = 'Tool chat request failed.';
    final id = error.requestId;
    final retry = error.retryAfter;
    return switch (error) {
      MimoInvalidResponseException() => const MimoInvalidResponseException(
          'Expected a complete assistant reply with valid tool calls or final text.'),
      MimoAuthenticationException() =>
        MimoAuthenticationException(message, requestId: id, retryAfter: retry),
      MimoRateLimitException() =>
        MimoRateLimitException(message, requestId: id, retryAfter: retry),
      MimoServerException() => MimoServerException(message,
          statusCode: error.statusCode!, requestId: id, retryAfter: retry),
      MimoApiException() => MimoApiException(message,
          statusCode: error.statusCode!, requestId: id, retryAfter: retry),
      MimoNetworkException() =>
        MimoNetworkException(message, phase: error.phase),
      _ => MimoException(message, statusCode: error.statusCode),
    };
  }

  /// Maps an HTTP client exception to [MimoNetworkException].
  static MimoNetworkException fromClientException(
    http.ClientException e,
  ) {
    return MimoNetworkException(e.message, details: e);
  }

  static (String, Object?) _extractError(String body) {
    const unknown = 'Unknown error';
    try {
      final json = jsonDecode(body);
      if (json is Map<String, dynamic>) {
        final error = json['error'];
        final message = error is Map ? error['message'] : json['message'];
        final code = error is Map ? error['code'] : null;
        return (
          message is String ? message : unknown,
          code is String || code is num ? code : null,
        );
      }
    } on FormatException {
      if (body.length <= 500) return (body, null);
    }
    return (unknown, null);
  }

  static String? _header(Map<String, String> headers, String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name) return entry.value;
    }
    return null;
  }

  /// Expired dates allow an immediate retry but have no outstanding hint.
  static Duration? retryAfter(Map<String, String> headers,
      {bool forRetry = false}) {
    final value = _header(headers, 'retry-after')?.trim();
    if (value == null) return null;
    if (RegExp(r'^[0-9]+$').hasMatch(value)) {
      // Saturate unrepresentable hints instead of overflowing into a short wait.
      const maxSeconds = 9223372036854;
      final seconds = int.tryParse(value, radix: 10);
      return Duration(
          seconds:
              seconds == null || seconds > maxSeconds ? maxSeconds : seconds);
    }

    final date = _httpDate(value);
    if (date == null) return null;
    final remaining = date.difference(DateTime.now().toUtc());
    if (remaining.isNegative) return forRetry ? Duration.zero : null;
    // Timers use whole milliseconds. Round up to avoid sending early.
    return Duration(milliseconds: (remaining.inMicroseconds + 999) ~/ 1000);
  }

  // Parse IMF-fixdate without dart:io. DateTime normalizes out-of-range
  // components, so validate the calendar date as well as the wire format.
  static DateTime? _httpDate(String value) {
    final match = RegExp(
      r'^([A-Z][a-z]{2}), (\d{2}) ([A-Z][a-z]{2}) (\d{4}) '
      r'(\d{2}):(\d{2}):(\d{2}) GMT$',
    ).firstMatch(value);
    if (match == null) return null;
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
    final day = int.parse(match[2]!);
    final month = months.indexOf(match[3]!) + 1;
    final year = int.parse(match[4]!);
    final hour = int.parse(match[5]!);
    final minute = int.parse(match[6]!);
    final second = int.parse(match[7]!);
    if (month == 0 || hour > 23 || minute > 59 || second > 59) return null;
    final date = DateTime.utc(year, month, day, hour, minute, second);
    if (date.day != day || days[date.weekday - 1] != match[1]) return null;
    return date;
  }
}
