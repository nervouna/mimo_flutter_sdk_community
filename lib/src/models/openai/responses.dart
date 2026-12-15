/// Input and options shared by `responses` and `responsesStream`.
///
/// The constructor checks the shape of [input] and range of [maxOutputTokens].
/// Nested maps must be JSON-encodable. They are passed through by reference,
/// so avoid mutating them while the request is in use.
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

  /// Model ID sent verbatim, including IDs outside `MimoModel`.
  final String model;

  /// A prompt string or a list whose elements are `Map<String, dynamic>`.
  /// Other shapes throw [ArgumentError]. Include prior input items here
  /// when continuing a conversation.
  final Object input;

  /// Top-level guidance sent separately from [input].
  final String? instructions;

  /// Output budget sent as `max_output_tokens`. Values outside 1 through
  /// 131072 inclusive throw [RangeError] during construction.
  final int? maxOutputTokens;

  /// Sent as the nested `reasoning.effort` string without local validation.
  final String? reasoningEffort;

  /// Responses tool definitions in JSON form. Inspect [ResponsesResult.output]
  /// for calls. Supplying definitions does not execute local functions.
  final List<Map<String, dynamic>>? tools;

  /// Tool selection policy sent as a string in `tool_choice`, such as `auto`.
  final String? toolChoice;

  /// Output settings sent under `text`, for example
  /// `{'format': {'type': 'json_object'}}`. [ResponsesResult.outputText]
  /// remains a string even when requesting JSON.
  final Map<String, dynamic>? text;

  /// Omits null options and the `stream` key. The client sets `stream`
  /// according to the method used to send this request.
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

Never _invalid() =>
    throw const FormatException('Malformed Responses API payload.');

/// A response with original metadata, including usage and tool calls.
class ResponsesResult {
  ResponsesResult._(
      this.raw, this.id, this.status, this.output, this.outputText);

  /// Original payload. Read `raw['usage']` for provider accounting when
  /// present. A missing value gives no token count. Keep this map private.
  final Map<String, dynamic> raw;

  final String id;

  /// Provider status. A nonempty [outputText] alone does not imply completion.
  final String status;

  /// All output items in order, including function calls and unknown types.
  final List<Map<String, dynamic>> output;

  /// Joins `output_text` parts of message items without separators.
  /// Empty when no such text is present, including tool-only output.
  final String outputText;

  factory ResponsesResult.fromJson(Map<String, dynamic> json) {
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

  /// Original event data, which may include private inputs or output.
  final Map<String, dynamic> raw;

  /// JSON event type, falling back to the SSE event name when absent.
  final String type;

  /// String fragment, or null for a missing or non-string delta.
  /// Only append as answer text when [type] is `response.output_text.delta`,
  /// for which the decoder requires a string.
  final String? delta;

  /// Nested response when supplied. Its text can include earlier deltas,
  /// so appending it to a live preview can duplicate output.
  final ResponsesResult? response;

  factory ResponsesEvent.fromJson(Map<String, dynamic> json,
      {String? eventType}) {
    final type = json['type'] ?? eventType;
    if (type is! String || type.isEmpty) _invalid();
    final nested = json['response'];
    if (nested != null && nested is! Map<String, dynamic>) _invalid();
    final delta = json['delta'];
    if (type == 'response.output_text.delta' && delta is! String) _invalid();
    return ResponsesEvent._(json, type, delta is String ? delta : null,
        nested == null ? null : ResponsesResult.fromJson(nested));
  }
}
