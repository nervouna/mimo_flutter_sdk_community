import 'dart:convert';

import '../../utils/json_extractor.dart';

/// OpenAI tool definitions.
///
/// Tools can be function tools or the web_search tool.
sealed class OpenAITool {
  const OpenAITool();

  Map<String, dynamic> toJson();

  factory OpenAITool.function({
    required String name,
    String? description,
    Map<String, dynamic>? parameters,
    bool strict,
  }) = OpenAIFunctionToolDef;

  factory OpenAITool.webSearch({
    int? maxKeyword,
    bool? forceSearch,
    int? limit,
    OpenAIUserLocation? userLocation,
  }) = OpenAIWebSearchToolDef;
}

/// Function tool definition.
///
/// ```json
/// {"type": "function", "function": {"name": "...", "description": "...", "parameters": {...}}}
/// ```
class OpenAIFunctionToolDef extends OpenAITool {
  const OpenAIFunctionToolDef({
    required this.name,
    this.description,
    this.parameters,
    this.strict = false,
  });

  final String name;
  final String? description;
  final Map<String, dynamic>? parameters;
  final bool strict;

  @override
  Map<String, dynamic> toJson() {
    final function = <String, dynamic>{'name': name};
    if (description != null) function['description'] = description;
    if (parameters != null) function['parameters'] = parameters;
    function['strict'] = strict;
    return {'type': 'function', 'function': function};
  }
}

/// Web search tool definition.
///
/// ```json
/// {"type": "web_search", "max_keyword": 3, "force_search": true, "limit": 1}
/// ```
class OpenAIWebSearchToolDef extends OpenAITool {
  const OpenAIWebSearchToolDef({
    this.maxKeyword,
    this.forceSearch,
    this.limit,
    this.userLocation,
  });

  final int? maxKeyword;
  final bool? forceSearch;
  final int? limit;
  final OpenAIUserLocation? userLocation;

  @override
  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{'type': 'web_search'};
    if (maxKeyword != null) json['max_keyword'] = maxKeyword;
    if (forceSearch != null) json['force_search'] = forceSearch;
    if (limit != null) json['limit'] = limit;
    if (userLocation != null) json['user_location'] = userLocation!.toJson();
    return json;
  }
}

/// User location for web search.
class OpenAIUserLocation {
  const OpenAIUserLocation({
    this.country,
    this.region,
    this.city,
    this.timezone,
  });

  final String? country;
  final String? region;
  final String? city;
  final String? timezone;

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{'type': 'approximate'};
    if (country != null) json['country'] = country;
    if (region != null) json['region'] = region;
    if (city != null) json['city'] = city;
    if (timezone != null) json['timezone'] = timezone;
    return json;
  }
}

/// Tool call from the model's response.
class OpenAIToolCall {
  const OpenAIToolCall({
    required this.id,
    required this.type,
    required this.function,
  });

  final String id;
  final String type;
  final OpenAIToolCallFunction function;

  factory OpenAIToolCall.fromJson(Map<String, dynamic> json) {
    return OpenAIToolCall(
      id: JsonExtractor.string(json, 'id'),
      type: JsonExtractor.string(json, 'type'),
      function: OpenAIToolCallFunction.fromJson(
        JsonExtractor.map(json, 'function'),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'function': function.toJson(),
      };
}

/// Function call details from the model.
class OpenAIToolCallFunction {
  const OpenAIToolCallFunction({
    required this.name,
    required this.arguments,
  });

  final String name;

  /// JSON string of arguments.
  final String arguments;

  factory OpenAIToolCallFunction.fromJson(Map<String, dynamic> json) {
    return OpenAIToolCallFunction(
      name: JsonExtractor.string(json, 'name'),
      arguments: JsonExtractor.string(json, 'arguments'),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'arguments': arguments,
      };

  /// Parses [arguments] as a JSON object, including an empty object.
  ///
  /// Throws [FormatException] without including the arguments if the JSON is
  /// malformed or has a non-object root.
  Map<String, dynamic> parseArguments() {
    final Object? decoded;
    try {
      decoded = jsonDecode(arguments);
    } on FormatException {
      throw const FormatException('Invalid tool argument JSON.');
    }
    if (decoded is Map<String, dynamic>) return decoded;
    throw const FormatException('Expected a JSON object for tool arguments.');
  }

  /// Returns an empty map on failure. Use [parseArguments] to detect errors.
  Map<String, dynamic> get parsedArguments {
    try {
      return parseArguments();
    } on FormatException {
      return <String, dynamic>{};
    }
  }
}

/// One streamed tool call fragment. Only [index] is required.
///
/// [name] and [arguments] come from the nested `function` object. Any of
/// these fields may arrive in a later event for the same tool index.
class OpenAIToolCallDelta {
  OpenAIToolCallDelta({
    required this.index,
    this.id,
    this.type,
    this.name,
    this.arguments,
  }) {
    if (index < 0) {
      throw ArgumentError.value(index, 'index', 'Must be nonnegative');
    }
  }

  /// Tool index within a single choice.
  final int index;
  final String? id;
  final String? type;
  final String? name;

  /// Raw fragment, which may contain only part of a JSON token.
  final String? arguments;

  /// Uses the entry's zero-based [position] when the wire index is absent.
  factory OpenAIToolCallDelta.fromJson(Map<String, dynamic> json,
      {int position = 0}) {
    final index = json.containsKey('index') ? json['index'] : position;
    if (index is! int || index < 0) {
      throw const FormatException('Expected a nonnegative integer tool index.');
    }
    final function = json['function'];
    if (function != null && function is! Map<String, dynamic>) {
      throw const FormatException('Expected an object for tool function.');
    }

    String? field(Object? value, String key) {
      if (value is String?) return value;
      throw FormatException('Expected a string for tool call $key.');
    }

    return OpenAIToolCallDelta(
      index: index,
      id: field(json['id'], 'id'),
      type: field(json['type'], 'type'),
      name: field(function?['name'], 'name'),
      arguments: field(function?['arguments'], 'arguments'),
    );
  }
}

/// Collects streamed tool calls for **one choice** in a chat completion.
///
/// Keep a separate accumulator for each choice index. Tool indexes are local
/// to a choice and can be interleaved or reused by other choices.
///
/// ```dart
/// final byChoice = <int, OpenAIToolCallAccumulator>{};
/// await for (final chunk in client.chatStream(request)) {
///   for (final choice in chunk.choices) {
///     final calls = byChoice.putIfAbsent(
///         choice.index, OpenAIToolCallAccumulator.new);
///     choice.delta.toolCallDeltas?.forEach(calls.add);
///   }
/// }
/// final firstChoiceCalls = byChoice[0]?.finish();
/// ```
class OpenAIToolCallAccumulator {
  final _calls = <int, _PendingToolCall>{};

  /// Appends raw arguments in arrival order. Repeated metadata must agree
  /// with previous values for the same index or [StateError] is thrown.
  void add(OpenAIToolCallDelta delta) {
    final call = _calls.putIfAbsent(delta.index, _PendingToolCall.new);
    call.add(delta);
  }

  /// Returns calls in ascending tool index order after the choice ends.
  ///
  /// Throws [StateError] for missing fields. Use
  /// [OpenAIToolCallFunction.parseArguments] to validate the assembled JSON.
  List<OpenAIToolCall> finish() {
    final indexes = _calls.keys.toList()..sort();
    return [for (final index in indexes) _calls[index]!.finish(index)];
  }
}

class _PendingToolCall {
  String? id;
  String? type;
  String? name;
  final arguments = StringBuffer();

  void add(OpenAIToolCallDelta delta) {
    void check(String field, String? previous, String? incoming) {
      if (previous != null && incoming != null && previous != incoming) {
        throw StateError('Conflicting $field for tool index ${delta.index}.');
      }
    }

    check('id', id, delta.id);
    check('type', type, delta.type);
    check('name', name, delta.name);
    id ??= delta.id;
    type ??= delta.type;
    name ??= delta.name;
    if (delta.arguments != null) arguments.write(delta.arguments);
  }

  OpenAIToolCall finish(int index) {
    String require(String field, String? value) {
      if (value == null || value.trim().isEmpty) {
        throw StateError('Missing $field for tool index $index.');
      }
      return value;
    }

    return OpenAIToolCall(
      id: require('id', id),
      type: require('type', type),
      function: OpenAIToolCallFunction(
        name: require('name', name),
        arguments: require('arguments', arguments.toString()),
      ),
    );
  }
}

/// Tool choice configuration.
class OpenAIToolChoice {
  const OpenAIToolChoice.auto() : _value = 'auto';
  const OpenAIToolChoice.none() : _value = 'none';
  const OpenAIToolChoice.required_() : _value = 'required';
  factory OpenAIToolChoice.function(String name) =>
      OpenAIToolChoice._({'type': 'function', 'function': {'name': name}});

  const OpenAIToolChoice._(this._value);

  final dynamic _value;

  dynamic toJson() => _value;
}

/// Response format configuration.
class OpenAIResponseFormat {
  const OpenAIResponseFormat.text() : type = 'text';
  const OpenAIResponseFormat.jsonObject() : type = 'json_object';

  final String type;

  Map<String, dynamic> toJson() => {'type': type};
}

/// Thinking mode configuration for requests.
class OpenAIThinkingConfig {
  const OpenAIThinkingConfig.enabled() : type = 'enabled';
  const OpenAIThinkingConfig.disabled() : type = 'disabled';

  final String type;

  Map<String, dynamic> toJson() => {'type': type};
}
