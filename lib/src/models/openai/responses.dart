import '../../errors/mimo_exception.dart';

/// A text prompt or a list of input items for the Responses API.
class ResponsesRequest {
  ResponsesRequest({
    required this.model,
    required this.input,
    this.instructions,
    this.maxOutputTokens,
    this.reasoningEffort,
    this.tools,
    this.toolChoice,
    this.text,
  }) {
    final items = input;
    if (items is! String &&
        (items is! List ||
            items.any((item) => item is! Map<String, dynamic>))) {
      throw ArgumentError('input must be text or a list of JSON objects.');
    }
    final limit = maxOutputTokens;
    if (limit != null) {
      RangeError.checkValueInInterval(limit, 1, 131072, 'maxOutputTokens');
    }
  }

  final String model;
  final Object input;
  final String? instructions;
  final int? maxOutputTokens;
  final String? reasoningEffort;
  final List<Map<String, dynamic>>? tools;
  final String? toolChoice;
  final Map<String, dynamic>? text;

  Map<String, dynamic> toJson() => {
        'model': model,
        'input': input,
        if (instructions != null) 'instructions': instructions,
        if (maxOutputTokens != null) 'max_output_tokens': maxOutputTokens,
        if (reasoningEffort != null) 'reasoning': {'effort': reasoningEffort},
        if (tools != null) 'tools': tools,
        if (toolChoice != null) 'tool_choice': toolChoice,
        if (text != null) 'text': text,
      };
}

Never _invalid() => throw const MimoInvalidResponseException(
    'Malformed Responses API payload.');

void _checkError(Map<String, dynamic> json) {
  if (json['error'] != null || json['status'] == 'failed') {
    throw MimoApiException('Responses API request failed.',
        statusCode: 200, details: json);
  }
}

/// A response with original metadata, including usage and tool calls.
class ResponsesResult {
  ResponsesResult._(
      this.raw, this.id, this.status, this.output, this.outputText);
  final Map<String, dynamic> raw;
  final String id;
  final String status;
  final List<Map<String, dynamic>> output;
  final String outputText;

  factory ResponsesResult.fromJson(Map<String, dynamic> json) {
    _checkError(json);
    final id = json['id'];
    final status = json['status'];
    final items = json['output'];
    if (id is! String || status is! String || items is! List) _invalid();
    final output = <Map<String, dynamic>>[];
    final text = StringBuffer();
    for (final item in items) {
      if (item is! Map<String, dynamic>) _invalid();
      output.add(item);
      if (item['type'] != 'message') continue;
      final content = item['content'];
      if (content is! List) _invalid();
      for (final part in content) {
        if (part is! Map<String, dynamic>) _invalid();
        if (part['type'] == 'output_text') {
          final value = part['text'];
          if (value is! String) _invalid();
          text.write(value);
        }
      }
    }
    return ResponsesResult._(json, id, status, output, text.toString());
  }
}

/// A streamed event. Unrecognized event types remain accessible via [raw].
class ResponsesEvent {
  ResponsesEvent._(this.raw, this.type, this.delta, this.response);
  final Map<String, dynamic> raw;
  final String type;
  final String? delta;
  final ResponsesResult? response;

  factory ResponsesEvent.fromJson(Map<String, dynamic> json,
      {String? eventType}) {
    final type = json['type'] ?? eventType;
    _checkError(json);
    if (type == 'response.failed' ||
        type == 'error' ||
        type == 'response.error' ||
        eventType == 'error' ||
        eventType == 'response.failed') {
      throw MimoApiException('Responses API stream failed.',
          statusCode: 200, details: json);
    }
    if (type is! String || type.isEmpty) _invalid();
    final nested = json['response'];
    if (nested != null && nested is! Map<String, dynamic>) _invalid();
    final delta = json['delta'];
    if (type == 'response.output_text.delta' && delta is! String) _invalid();
    return ResponsesEvent._(json, type, delta is String ? delta : null,
        nested == null ? null : ResponsesResult.fromJson(nested));
  }
}
