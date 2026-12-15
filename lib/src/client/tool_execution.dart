part of 'mimo_client.dart';

/// A local function explicitly enabled for one [MimoClient.generateText] run.
///
/// Treat arguments as untrusted model output. The application must validate
/// them against [parameters], obtain user consent, enforce timeouts and manage
/// side effects. Only return data you can send to the model. Never evaluate
/// model-supplied code. No functions are discovered or run automatically
/// outside the supplied list.
final class MimoTool {
  const MimoTool({
    required this.name,
    this.description,
    required this.parameters,
    required this.execute,
  });

  /// Unique, case-sensitive name of 1–64 ASCII letters, digits, `_` or `-`.
  final String name;
  final String? description;

  /// JSON schema describing an object. The SDK checks the argument object's
  /// shape at the root only and leaves schema enforcement to [execute].
  final Map<String, dynamic> parameters;

  /// Returns plain text or a JSON-encodable value, including null.
  final FutureOr<Object?> Function(Map<String, dynamic>) execute;
}

const _maxToolCalls = 32;
const _invalidReply = MimoInvalidResponseException(
  'Expected a complete assistant reply with valid tool calls or final text.',
);

Future<String> _generateWithTools(MimoHttp http, OpenAIChatRequest request,
    List<MimoTool> tools, int maxSteps) async {
  final registry = <String, MimoTool>{};
  final namePattern = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');
  for (final tool in tools) {
    if (!namePattern.hasMatch(tool.name) || registry.containsKey(tool.name)) {
      throw ArgumentError('Expected valid, unique tool names.');
    }
    registry[tool.name] = tool;
  }

  final body = request.toJson();
  body['tools'] = [
    for (final tool in registry.values)
      OpenAITool.function(
        name: tool.name,
        description: tool.description,
        parameters: _snapshotSchema(tool.parameters),
      ).toJson(),
  ];
  final messages = body['messages'] as List<Map<String, dynamic>>;
  final seen = <String>{};
  for (var step = 1;; step++) {
    final (choice, original) = await _requestToolChoice(http, body);
    final message = choice.message;
    if (message.role != 'assistant' ||
        message.refusal?.trim().isNotEmpty == true ||
        message.toolCallId != null) {
      throw _invalidReply;
    }

    final calls = message.toolCalls;
    if (calls == null || calls.isEmpty) {
      final text = message.content;
      if (choice.finishReason != 'stop' ||
          text is! String ||
          text.trim().isEmpty) {
        throw _invalidReply;
      }
      return text;
    }

    if (choice.finishReason != 'tool_calls') throw _invalidReply;
    if (step >= maxSteps) {
      throw const MimoToolException('No follow-up model request remains.');
    }
    if (calls.length > _maxToolCalls - seen.length) {
      throw const MimoToolException('Tool callback limit exceeded.');
    }

    // Materialize every checked call before starting even the first callback.
    final batch = [
      for (final call in calls) _prepareCall(call, registry, seen),
    ];
    messages.add(original);
    for (final (id, tool, arguments) in batch) {
      try {
        final result = await tool.execute(arguments);
        final text = result is String ? result : jsonEncode(result);
        messages
            .add(OpenAIMessage.tool(toolCallId: id, content: text).toJson());
      } catch (_) {
        // Both callback exceptions and JSON errors can carry private data.
        throw const MimoToolException(
            'Tool execution or result encoding failed.');
      }
    }
  }
}

Map<String, dynamic> _snapshotSchema(Map<String, dynamic> schema) {
  const message = 'Expected a JSON-encodable object schema.';
  try {
    final copy = jsonDecode(jsonEncode(schema)) as Map<String, dynamic>;
    if (!copy.containsKey('type') || copy['type'] == 'object') return copy;
  } catch (_) {
    // Discard any payload retained by the encoder.
    throw ArgumentError(message);
  }
  throw ArgumentError(message);
}

(String, MimoTool, Map<String, dynamic>) _prepareCall(
    OpenAIToolCall call, Map<String, MimoTool> registry, Set<String> seen) {
  final tool = registry[call.function.name];
  if (tool == null ||
      call.type != 'function' ||
      call.id.trim().isEmpty ||
      !seen.add(call.id)) {
    throw _invalidReply;
  }
  try {
    return (call.id, tool, call.function.parseArguments());
  } on FormatException {
    throw _invalidReply;
  }
}

typedef _ToolChoice = (OpenAIChoice, Map<String, dynamic>);

// Keep the original assistant object for replay. The normal chat round trip
// drops fields such as name and explicit null content, and coerces indices.
_ToolChoice _decodeToolChoice(Map<String, dynamic> json) {
  final choices = OpenAIChatResponse.fromJson(json).choices;
  final index = choices.indexWhere((c) => c.index == 0);
  if (index < 0 || choices.lastIndexWhere((c) => c.index == 0) != index) {
    throw _invalidReply;
  }
  final raw = json['choices'][index];
  final original = raw['message'] as Map<String, dynamic>;
  final content = original['content'];
  if (raw['index'] is! int ||
      original['name'] is! String? ||
      (content != null && content is! String && content is! List) ||
      (content is List && content.any((part) => part['type'] != 'text'))) {
    throw _invalidReply;
  }
  return (choices[index], original);
}

Future<_ToolChoice> _requestToolChoice(
    MimoHttp http, Map<String, dynamic> body) async {
  try {
    final response =
        await http.post('/v1/chat/completions', body, redactErrors: true);
    return decodeReply<_ToolChoice>(response.bodyBytes, _decodeToolChoice,
        redact: true);
  } on JsonUnsupportedObjectError {
    // A request encoding error can retain the partially encoded conversation.
    throw const MimoToolException('Tool request encoding failed.');
  } on MimoInvalidResponseException {
    // JsonExtractor can retain the offending field in details.
    throw _invalidReply;
  } on MimoException catch (error) {
    // A provider can echo prompts, arguments or results in its error body.
    const message = 'Tool chat request failed.';
    final id = error.requestId;
    final retry = error.retryAfter;
    throw switch (error) {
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
}
