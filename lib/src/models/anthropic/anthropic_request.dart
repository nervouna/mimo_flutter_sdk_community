import 'anthropic_content.dart';
import 'anthropic_tool.dart';

/// A Messages request for either `messages` or `messagesStream`.
///
/// Null options are omitted. The constructor does not enforce model-specific
/// sampling ranges or token budgets.
class AnthropicMessagesRequest {
  const AnthropicMessagesRequest({
    required this.model,
    required this.maxTokens,
    required this.messages,
    this.system,
    this.temperature,
    this.topP,
    this.topK,
    this.tools,
    this.toolChoice,
    this.thinking,
    this.stopSequences,
  });

  /// Model ID sent verbatim, including IDs outside `MimoModel`.
  final String model;

  /// Required output budget, always sent as `max_tokens`. Check the reply's
  /// `stop_reason` for `max_tokens` before treating the result as complete.
  final int maxTokens;

  /// Turns in send order. Text constructors wrap each string in a text block.
  /// Supply the system prompt separately via [system].
  final List<AnthropicMessage> messages;

  /// Top-level prompt. Only a string or a typed `List<AnthropicContent>`
  /// is serialized. Other values are silently omitted.
  final Object? system;

  /// Sampling temperature. An explicit zero is preserved.
  final double? temperature;

  /// Cumulative probability cutoff for nucleus sampling (`top_p`).
  final double? topP;

  /// Candidate count for top-k sampling (`top_k`).
  final int? topK;

  /// Tool definitions sent with their optional input schemas. Validate any
  /// returned tool-use blocks before invoking local code.
  final List<AnthropicTool>? tools;

  /// Selection policy sent as an object with a `type`. A named tool adds
  /// `name` without checking it against [tools].
  final AnthropicToolChoice? toolChoice;

  /// Sends an explicit thinking mode and, when supplied, `budget_tokens`.
  /// Omitting this field differs from sending `disabled`.
  final AnthropicThinkingConfig? thinking;

  /// Requested stop strings, sent as `stop_sequences`. The response can
  /// identify the matched string separately from the stop reason.
  final List<String>? stopSequences;

  /// Returns a fresh map with `stream` set to false. Use `messages` for a single
  /// response or `messagesStream` for streaming. When building a streaming body
  /// manually, set the flag on the returned map.
  ///
  /// ```dart
  /// final body = request.toJson()..['stream'] = true;
  /// ```
  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      'model': model,
      'max_tokens': maxTokens,
      'messages': messages.map((m) => m.toJson()).toList(),
      'stream': false,
    };
    if (system is String) {
      json['system'] = system;
    } else if (system is List<AnthropicContent>) {
      json['system'] =
          (system as List<AnthropicContent>).map((c) => c.toJson()).toList();
    }
    if (temperature != null) json['temperature'] = temperature;
    if (topP != null) json['top_p'] = topP;
    if (topK != null) json['top_k'] = topK;
    if (tools != null) {
      json['tools'] = tools!.map((t) => t.toJson()).toList();
    }
    if (toolChoice != null) json['tool_choice'] = toolChoice!.toJson();
    if (thinking != null) json['thinking'] = thinking!.toJson();
    if (stopSequences != null) json['stop_sequences'] = stopSequences;
    return json;
  }
}

/// A message in the Anthropic format.
class AnthropicMessage {
  const AnthropicMessage({
    required this.role,
    required this.content,
  });

  /// Create a user message with text.
  AnthropicMessage.user(String text)
      : role = 'user',
        content = [AnthropicTextContent(text)];

  /// Create a user message with content blocks.
  AnthropicMessage.userBlocks(List<AnthropicContent> blocks)
      : role = 'user',
        content = blocks;

  /// Create an assistant message with text.
  AnthropicMessage.assistant(String text)
      : role = 'assistant',
        content = [AnthropicTextContent(text)];

  /// Create an assistant message with content blocks.
  AnthropicMessage.assistantBlocks(List<AnthropicContent> blocks)
      : role = 'assistant',
        content = blocks;

  final String role;

  /// Blocks serialized in order, including any tool or thinking blocks.
  final List<AnthropicContent> content;

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content.map((c) => c.toJson()).toList(),
      };

  factory AnthropicMessage.fromJson(Map<String, dynamic> json) {
    final contentValue = json['content'];
    List<AnthropicContent> parsedContent;
    if (contentValue is String) {
      parsedContent = [AnthropicTextContent(contentValue)];
    } else if (contentValue is List) {
      parsedContent = contentValue
          .map((e) =>
              AnthropicContent.fromJson(e as Map<String, dynamic>))
          .toList();
    } else {
      parsedContent = [];
    }
    return AnthropicMessage(
      role: json['role'] as String,
      content: parsedContent,
    );
  }
}

/// Thinking mode configuration for Anthropic requests.
class AnthropicThinkingConfig {
  const AnthropicThinkingConfig.enabled({this.budgetTokens})
      : type = 'enabled';
  const AnthropicThinkingConfig.disabled()
      : type = 'disabled',
        budgetTokens = null;

  final String type;
  final int? budgetTokens;

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{'type': type};
    if (budgetTokens != null) json['budget_tokens'] = budgetTokens;
    return json;
  }
}
