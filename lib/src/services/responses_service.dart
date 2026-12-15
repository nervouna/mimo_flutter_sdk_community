import '../errors/mimo_exception.dart';
import '../models/openai/responses.dart';
import 'decoding.dart';
import 'mimo_http.dart';

class ResponsesService {
  ResponsesService(this._http);
  final MimoHttp _http;
  static const _path = '/v1/responses';

  static void _checkFailure(Map<String, dynamic> json, {String? eventType}) {
    const failures = {'response.failed', 'response.error'};
    final nested = json['response'];
    if (json['status'] == 'failed' ||
        failures.contains(eventType) ||
        failures.contains(json['type']) ||
        (nested is Map<String, dynamic> &&
            (nested['error'] != null || nested['status'] == 'failed'))) {
      throw MimoApiException('Responses API request failed.',
          statusCode: 200, details: json);
    }
  }

  // The model retains unknown output items and parts. Each still needs a type.
  static void _checkOutput(ResponsesResult result) {
    for (final item in result.output) {
      if (item['type'] is! String) throw invalidResponse;
      if (item['type'] == 'message') {
        for (final part in item['content'] as List) {
          if (part['type'] is! String) throw invalidResponse;
        }
      }
    }
  }

  Future<ResponsesResult> responses(ResponsesRequest request) async {
    final reply =
        await _http.post(_path, {...request.toJson(), 'stream': false});
    return decodeReply(reply.bodyBytes, (json) {
      _checkFailure(json);
      final result = ResponsesResult.fromJson(json);
      _checkOutput(result);
      return result;
    });
  }

  Stream<ResponsesEvent> responsesStream(ResponsesRequest request) {
    final bytes = _http.stream(_path, {...request.toJson(), 'stream': true});
    return decodeEvents(bytes, (json, eventType) {
      _checkFailure(json, eventType: eventType);
      final event = ResponsesEvent.fromJson(json, eventType: eventType);
      const lifecycle = {
        'response.created',
        'response.queued',
        'response.in_progress',
        'response.completed',
        'response.incomplete',
      };
      final response = event.response;
      if (response != null) {
        _checkOutput(response);
      } else if (lifecycle.contains(event.type)) {
        throw invalidResponse;
      }
      return event;
    });
  }
}
