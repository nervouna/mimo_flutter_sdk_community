import '../../utils/json_extractor.dart';
import 'anthropic_content.dart';

/// Anthropic messages response.
class AnthropicMessagesResponse {
  const AnthropicMessagesResponse({
    required this.id,
    required this.type,
    required this.role,
    required this.content,
    required this.model,
    required this.stopReason,
    this.stopSequence,
    this.usage,
  });

  final String id;
  final String type;
  final String role;

  /// Blocks in response order. Select [AnthropicTextContent] for display
  /// and handle tool requests and thinking blocks separately.
  final List<AnthropicContent> content;
  final String model;

  /// Raw `stop_reason` if supplied. Distinguish `end_turn` from a token
  /// limit (`max_tokens`) or a request for a tool (`tool_use`).
  final String? stopReason;

  /// Matched stop string when reported separately from [stopReason].
  final String? stopSequence;

  /// Null when this message carries no accounting. During streaming check
  /// later `message_delta` events for additional counts.
  final AnthropicUsage? usage;

  factory AnthropicMessagesResponse.fromJson(Map<String, dynamic> json) {
    return AnthropicMessagesResponse(
      id: JsonExtractor.string(json, 'id'),
      type: JsonExtractor.string(json, 'type'),
      role: JsonExtractor.string(json, 'role'),
      content: JsonExtractor.list(json, 'content')
          .map((e) =>
              AnthropicContent.fromJson(e as Map<String, dynamic>))
          .toList(),
      model: JsonExtractor.string(json, 'model'),
      stopReason: json['stop_reason'] as String?,
      stopSequence: json['stop_sequence'] as String?,
      usage: json['usage'] != null
          ? AnthropicUsage.fromJson(json['usage'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// Provider token counts. Each field is independently optional. For example,
/// an output count can arrive without an input count. Missing counts are
/// unknown and should not be treated as zero.
class AnthropicUsage {
  const AnthropicUsage({
    this.inputTokens,
    this.outputTokens,
    this.cacheCreationInputTokens,
    this.cacheReadInputTokens,
  });

  final int? inputTokens;
  final int? outputTokens;
  final int? cacheCreationInputTokens;
  final int? cacheReadInputTokens;

  factory AnthropicUsage.fromJson(Map<String, dynamic> json) {
    return AnthropicUsage(
      inputTokens: json['input_tokens'] as int?,
      outputTokens: json['output_tokens'] as int?,
      cacheCreationInputTokens:
          json['cache_creation_input_tokens'] as int?,
      cacheReadInputTokens: json['cache_read_input_tokens'] as int?,
    );
  }
}
