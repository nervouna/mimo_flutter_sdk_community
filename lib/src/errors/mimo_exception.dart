/// Base exception for all MiMo API errors.
class MimoException implements Exception {
  const MimoException(
    this.message, {
    this.statusCode,
    this.details,
    this.requestId,
    this.errorCode,
    this.retryAfter,
  });

  final String message;
  final int? statusCode;
  final Object? details;

  /// The server's x-request-id, if provided.
  final String? requestId;

  /// The string or numeric error.code, absent for redacted responses.
  final Object? errorCode;

  /// Remaining Retry-After delay, including hints above the 60 second limit.
  /// Missing, invalid or expired hints have no remaining delay.
  final Duration? retryAfter;

  /// HTTP statuses eligible for automatic retries before any output.
  static const retryableStatusCodes = {429, 502, 503, 504};

  /// Whether this is a transient HTTP status (429, 502, 503 or 504).
  ///
  /// Independent of the retry budget and server delay. Network failures,
  /// including timeouts, are never automatically replayed.
  bool get isRetryable => retryableStatusCodes.contains(statusCode);

  @override
  String toString() => 'MimoException($statusCode): $message';
}

/// The wait that timed out during an HTTP request.
enum MimoTimeoutPhase { headers, body }

/// Network connectivity error.
class MimoNetworkException extends MimoException {
  const MimoNetworkException(super.message, {super.details, this.phase});

  /// Waiting for response headers or for body data, null for other failures.
  final MimoTimeoutPhase? phase;

  @override
  String toString() => 'MimoNetworkException: $message';
}

/// Authentication failed (401).
class MimoAuthenticationException extends MimoException {
  const MimoAuthenticationException(super.message,
      {super.requestId, super.errorCode, super.retryAfter})
      : super(statusCode: 401);

  @override
  String toString() => 'MimoAuthenticationException: $message';
}

/// Rate limit exceeded (429).
class MimoRateLimitException extends MimoException {
  const MimoRateLimitException(super.message,
      {super.retryAfter, super.requestId, super.errorCode})
      : super(statusCode: 429);

  @override
  String toString() => 'MimoRateLimitException: $message';
}

/// Server error (5xx).
class MimoServerException extends MimoException {
  const MimoServerException(
    super.message, {
    required int super.statusCode,
    super.details,
    super.requestId,
    super.errorCode,
    super.retryAfter,
  });

  @override
  String toString() => 'MimoServerException($statusCode): $message';
}

/// API-level error (400, 403, 421).
class MimoApiException extends MimoException {
  const MimoApiException(
    super.message, {
    required int super.statusCode,
    super.details,
    super.requestId,
    super.errorCode,
    super.retryAfter,
  });

  @override
  String toString() => 'MimoApiException($statusCode): $message';
}

/// A tool callback, result encoding or execution budget failed.
class MimoToolException extends MimoException {
  const MimoToolException(super.message);

  @override
  String toString() => 'MimoToolException: $message';
}

/// Malformed response JSON.
class MimoInvalidResponseException extends MimoException {
  const MimoInvalidResponseException(super.message, {super.details});

  @override
  String toString() => 'MimoInvalidResponseException: $message';
}
