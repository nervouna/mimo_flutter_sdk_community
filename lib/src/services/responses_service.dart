import 'dart:convert';

import '../errors/mimo_exception.dart';
import '../models/openai/responses.dart';
import '../transport/sse_parser.dart';
import 'mimo_http.dart';

class ResponsesService {
  ResponsesService(this._http);
  final MimoHttp _http;
  static const _path = '/v1/responses';
  static const _malformed =
      MimoInvalidResponseException('Invalid Responses API encoding.');

  Map<String, dynamic> _decode(String data) {
    final json = jsonDecode(data);
    if (json is! Map<String, dynamic>) throw _malformed;
    return json;
  }

  Future<ResponsesResult> responses(ResponsesRequest request) async {
    final reply =
        await _http.post(_path, {...request.toJson(), 'stream': false});
    try {
      return ResponsesResult.fromJson(_decode(utf8.decode(reply.bodyBytes)));
    } on FormatException {
      throw _malformed;
    }
  }

  Stream<ResponsesEvent> responsesStream(ResponsesRequest request) {
    final bytes = _http.stream(_path, {...request.toJson(), 'stream': true});
    return SseParser.parse(bytes)
        .takeWhile((event) => !event.isDone)
        .map((event) => ResponsesEvent.fromJson(_decode(event.data),
            eventType: event.eventType))
        .handleError((Object error) => throw _malformed,
            test: (error) => error is FormatException);
  }
}
