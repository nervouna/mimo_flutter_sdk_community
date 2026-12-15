import 'dart:convert';

import '../errors/mimo_exception.dart';
import '../transport/sse_parser.dart';

const invalidResponse = MimoInvalidResponseException('Invalid API response.');

// Only guard the SDK's synchronous decoding, never the request or HTTP call.
T _decode<T>(T Function() parse) {
  try {
    return parse();
  } on FormatException {
    throw invalidResponse;
  } on TypeError {
    throw invalidResponse;
  } on RangeError {
    // Malformed embedded data URLs can fail during substring extraction.
    throw invalidResponse;
  } on UnsupportedError {
    // A JSON number can overflow to infinity before conversion to int.
    throw invalidResponse;
  }
}

Map<String, dynamic> _payload(String text,
    {String? eventType, bool redact = false}) {
  final json = jsonDecode(text);
  if (json is! Map<String, dynamic>) throw invalidResponse;
  if (eventType == 'error' ||
      json['type'] == 'error' ||
      json['error'] != null) {
    throw MimoApiException('API request failed.',
        statusCode: 200, details: redact ? null : json);
  }
  return json;
}

T decodeReply<T>(List<int> bytes, T Function(Map<String, dynamic>) parse,
        {bool redact = false}) =>
    _decode(() => parse(_payload(utf8.decode(bytes), redact: redact)));

Stream<T> decodeEvents<T>(Stream<List<int>> bytes,
    T Function(Map<String, dynamic>, String eventType) parse) {
  // MimoHttp forwards application errors and closes on the first failure.
  // Only translate FormatExceptions originating in the SSE UTF-8 decoder.
  FormatException? upstreamError;
  final source = bytes.handleError((Object error) {
    if (error is FormatException) upstreamError = error;
    throw error;
  });
  return SseParser.parse(source)
      .handleError((Object error) => throw invalidResponse,
          test: (error) =>
              error is FormatException && !identical(error, upstreamError))
      .takeWhile((event) => !event.isDone)
      .map((event) => _decode(() => parse(
          _payload(event.data, eventType: event.eventType), event.eventType)));
}
