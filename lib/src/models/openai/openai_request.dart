import 'openai_content.dart';
import 'openai_tool.dart';

/// A chat request for either `chat` or `chatStream`.
///
/// Null options are omitted. Sampling values and token limits are sent as
/// supplied. Check which combinations your model accepts.
class OpenAIChatRequest {
  const OpenAIChatRequest({
    required this.model,
    required this.messages,
    this.temperature,
    this.topP,
    this.maxCompletionTokens,
    this.tools,
    this.toolChoice,
    this.responseFormat,
    this.thinking,
    this.audio,
    this.frequencyPenalty,
    this.presencePenalty,
    this.stop,
  });

  /// Model ID sent verbatim, including IDs outside `MimoModel`.
  final String model;

  /// Conversation in send order. Include prior turns and any tool results
  /// needed for this request. The raw chat methods keep no history.
  final List<OpenAIMessage> messages;

  /// Sampling temperature. Zero is sent explicitly when supplied.
  final double? temperature;

  /// Cumulative probability cutoff for nucleus sampling (`top_p`).
  final double? topP;

  /// Requested output budget (`max_completion_tokens`). Check the reply's
  /// `finish_reason` for `length` before using potentially truncated output.
  final int? maxCompletionTokens;

  /// Function definitions or web search options. Declaring a function here
  /// does not register a local callback. Inspect the reply for tool calls.
  final List<OpenAITool>? tools;

  /// Sends `auto`, `none`, `required` or a named function object. The SDK
  /// does not check the name against [tools].
  final OpenAIToolChoice? toolChoice;

  /// Requests text or JSON object mode. Chat still returns a message.
  /// Decode and validate its content before using it as structured data.
  final OpenAIResponseFormat? responseFormat;

  /// Explicitly enables or disables thinking via `thinking.type`. Omit to
  /// leave this setting unspecified.
  final OpenAIThinkingConfig? thinking;

  /// Output voice and format. For audio input, use
  /// [OpenAIMessageContent.inputAudio] in a user message.
  final OpenAIAudioConfig? audio;

  /// Penalty based on how often a token has occurred (`frequency_penalty`).
  final double? frequencyPenalty;

  /// Penalty based on whether a token has occurred (`presence_penalty`).
  final double? presencePenalty;

  /// Stop sequences sent as a list, even for one entry. The SDK does not
  /// scan or trim the returned text for these sequences.
  final List<String>? stop;

  /// Returns a fresh map with `stream` set to false. Use `chat` for a single
  /// response or `chatStream` for streaming. When building a streaming body
  /// manually, set the flag on the returned map.
  ///
  /// ```dart
  /// final body = request.toJson()..['stream'] = true;
  /// ```
  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      'model': model,
      'messages': messages.map((m) => m.toJson()).toList(),
      'stream': false,
    };
    if (temperature != null) json['temperature'] = temperature;
    if (topP != null) json['top_p'] = topP;
    if (maxCompletionTokens != null) {
      json['max_completion_tokens'] = maxCompletionTokens;
    }
    if (tools != null) {
      json['tools'] = tools!.map((t) => t.toJson()).toList();
    }
    if (toolChoice != null) json['tool_choice'] = toolChoice!.toJson();
    if (responseFormat != null) {
      json['response_format'] = responseFormat!.toJson();
    }
    if (thinking != null) json['thinking'] = thinking!.toJson();
    if (audio != null) json['audio'] = audio!.toJson();
    if (frequencyPenalty != null) {
      json['frequency_penalty'] = frequencyPenalty;
    }
    if (presencePenalty != null) json['presence_penalty'] = presencePenalty;
    if (stop != null) json['stop'] = stop;
    return json;
  }
}

/// A message in the OpenAI chat format.
class OpenAIMessage {
  const OpenAIMessage({
    required this.role,
    this.content,
    this.name,
    this.toolCalls,
    this.toolCallId,
    this.reasoningContent,
    this.refusal,
  });

  /// Create a system message.
  OpenAIMessage.system(String text)
      : role = 'system',
        refusal = null,
        content = text,
        name = null,
        toolCalls = null,
        toolCallId = null,
        reasoningContent = null;

  /// Create a developer message.
  OpenAIMessage.developer(String text)
      : role = 'developer',
        refusal = null,
        content = text,
        name = null,
        toolCalls = null,
        toolCallId = null,
        reasoningContent = null;

  /// Create a user message with text.
  OpenAIMessage.user(String text)
      : role = 'user',
        refusal = null,
        content = text,
        name = null,
        toolCalls = null,
        toolCallId = null,
        reasoningContent = null;

  /// Create a user message with multimodal content.
  OpenAIMessage.userContent(List<OpenAIMessageContent> parts)
      : role = 'user',
        refusal = null,
        content = parts,
        name = null,
        toolCalls = null,
        toolCallId = null,
        reasoningContent = null;

  /// Create an assistant message.
  OpenAIMessage.assistant(String text, {this.reasoningContent})
      : role = 'assistant',
        refusal = null,
        content = text,
        name = null,
        toolCalls = null,
        toolCallId = null;

  /// Create a tool result message.
  OpenAIMessage.tool({
    required String this.toolCallId,
    required String this.content,
  })  : role = 'tool',
        refusal = null,
        name = null,
        toolCalls = null,
        reasoningContent = null;

  final String role;

  /// Plain text or an ordered `List<OpenAIMessageContent>`. Other values,
  /// including null on a tool-only message, are omitted from outgoing JSON.
  final dynamic content;
  final String? name;

  /// Assistant calls to retain when sending their results in a later request.
  final List<OpenAIToolCall>? toolCalls;

  /// Identifies the assistant call answered by this tool result.
  final String? toolCallId;

  /// Provider refusal text, omitted from outgoing messages.
  final String? refusal;

  /// Chain-of-thought content (for thinking mode, preserved across turns).
  final String? reasoningContent;

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{'role': role};
    if (content is String) {
      json['content'] = content;
    } else if (content is List<OpenAIMessageContent>) {
      json['content'] =
          (content as List<OpenAIMessageContent>).map((c) => c.toJson()).toList();
    }
    if (name != null) json['name'] = name;
    if (toolCalls != null) {
      json['tool_calls'] = toolCalls!.map((t) => t.toJson()).toList();
    }
    if (toolCallId != null) json['tool_call_id'] = toolCallId;
    if (reasoningContent != null) {
      json['reasoning_content'] = reasoningContent;
    }
    return json;
  }

  factory OpenAIMessage.fromJson(Map<String, dynamic> json) {
    final contentValue = json['content'];
    dynamic parsedContent;
    if (contentValue is String) {
      parsedContent = contentValue;
    } else if (contentValue is List) {
      parsedContent = contentValue
          .map((e) =>
              OpenAIMessageContent.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    List<OpenAIToolCall>? toolCalls;
    if (json['tool_calls'] != null) {
      toolCalls = (json['tool_calls'] as List)
          .map((e) => OpenAIToolCall.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    return OpenAIMessage(
      role: json['role'] as String,
      content: parsedContent,
      toolCalls: toolCalls,
      toolCallId: json['tool_call_id'] as String?,
      reasoningContent: json['reasoning_content'] as String?,
      refusal: json['refusal'] as String?,
    );
  }
}

/// Audio configuration for TTS requests.
class OpenAIAudioConfig {
  const OpenAIAudioConfig({
    this.format = 'wav',
    this.voice = 'mimo_default',
  });

  final String format;
  final String voice;

  Map<String, dynamic> toJson() => {
        'format': format,
        'voice': voice,
      };
}
