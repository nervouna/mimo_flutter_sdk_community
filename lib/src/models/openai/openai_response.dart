import '../../utils/json_extractor.dart';
import 'openai_request.dart';

/// OpenAI chat completion response.
class OpenAIChatResponse {
  const OpenAIChatResponse({
    required this.id,
    required this.object,
    required this.created,
    required this.model,
    required this.choices,
    this.usage,
    this.audio,
  });

  final String id;
  final String object;
  final int created;
  final String model;

  /// Alternatives identified by [OpenAIChoice.index]. An empty list has
  /// no answer. [text] selects index zero regardless of list order.
  final List<OpenAIChoice> choices;

  /// Token accounting when supplied. Null means unknown usage. A collected
  /// stream retains the last non-null report, including a trailing one.
  final OpenAIUsage? usage;

  /// Top-level audio, or audio assembled from a single streamed choice.
  /// Use `MimoClient.tts` to decode nested message audio into bytes.
  final OpenAIResponseAudio? audio;

  /// Plain text from choice index zero, or null if the choice is missing
  /// or its content is not a nonempty string.
  ///
  /// ```dart
  /// final response = await client.chat(request);
  /// final String? answer = response.text;
  /// ```
  String? get text {
    for (final choice in choices) {
      if (choice.index != 0) continue;
      final content = choice.message.content;
      return content is String && content.isNotEmpty ? content : null;
    }
    return null;
  }

  factory OpenAIChatResponse.fromJson(Map<String, dynamic> json) {
    return OpenAIChatResponse(
      id: JsonExtractor.string(json, 'id'),
      object: JsonExtractor.string(json, 'object'),
      created: JsonExtractor.integer(json, 'created'),
      model: JsonExtractor.string(json, 'model'),
      choices: JsonExtractor.list(json, 'choices')
          .map((e) => OpenAIChoice.fromJson(e as Map<String, dynamic>))
          .toList(),
      usage: json['usage'] != null
          ? OpenAIUsage.fromJson(json['usage'] as Map<String, dynamic>)
          : null,
      audio: json['audio'] != null
          ? OpenAIResponseAudio.fromJson(
              json['audio'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// A choice in the completion response.
class OpenAIChoice {
  const OpenAIChoice({
    required this.index,
    required this.message,
    this.finishReason,
  });

  /// Provider choice number. Use this to match deltas across chunks.
  final int index;

  /// Inspect tool calls and refusal as well as content before using a reply.
  final OpenAIMessage message;

  /// Raw `finish_reason`, null if absent. Check `length` for truncation and
  /// `tool_calls` for requested actions. Unknown strings are preserved.
  final String? finishReason;

  factory OpenAIChoice.fromJson(Map<String, dynamic> json) {
    return OpenAIChoice(
      index: JsonExtractor.integer(json, 'index'),
      message: OpenAIMessage.fromJson(
        JsonExtractor.map(json, 'message'),
      ),
      finishReason: json['finish_reason'] as String?,
    );
  }
}

/// Decoding a usage object requires prompt, completion and total token
/// counts. Missing breakdowns and their individual counts stay null.
class OpenAIUsage {
  const OpenAIUsage({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    this.completionTokensDetails,
    this.promptTokensDetails,
  });

  final int promptTokens;
  final int completionTokens;

  /// Total reported by the provider, read directly from `total_tokens`.
  final int totalTokens;
  final CompletionTokensDetails? completionTokensDetails;
  final PromptTokensDetails? promptTokensDetails;

  factory OpenAIUsage.fromJson(Map<String, dynamic> json) {
    return OpenAIUsage(
      promptTokens: JsonExtractor.integer(json, 'prompt_tokens'),
      completionTokens: JsonExtractor.integer(json, 'completion_tokens'),
      totalTokens: JsonExtractor.integer(json, 'total_tokens'),
      completionTokensDetails: json['completion_tokens_details'] != null
          ? CompletionTokensDetails.fromJson(
              json['completion_tokens_details'] as Map<String, dynamic>)
          : null,
      promptTokensDetails: json['prompt_tokens_details'] != null
          ? PromptTokensDetails.fromJson(
              json['prompt_tokens_details'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// Details about completion token usage.
class CompletionTokensDetails {
  const CompletionTokensDetails({this.reasoningTokens});

  final int? reasoningTokens;

  factory CompletionTokensDetails.fromJson(Map<String, dynamic> json) {
    return CompletionTokensDetails(
      reasoningTokens: json['reasoning_tokens'] as int?,
    );
  }
}

/// Details about prompt token usage.
class PromptTokensDetails {
  const PromptTokensDetails({
    this.cachedTokens,
    this.audioTokens,
    this.imageTokens,
    this.videoTokens,
  });

  final int? cachedTokens;
  final int? audioTokens;
  final int? imageTokens;
  final int? videoTokens;

  factory PromptTokensDetails.fromJson(Map<String, dynamic> json) {
    return PromptTokensDetails(
      cachedTokens: json['cached_tokens'] as int?,
      audioTokens: json['audio_tokens'] as int?,
      imageTokens: json['image_tokens'] as int?,
      videoTokens: json['video_tokens'] as int?,
    );
  }
}

/// Audio data from TTS responses.
class OpenAIResponseAudio {
  const OpenAIResponseAudio({this.id, this.data, this.transcript});

  final String? id;
  final String? data;
  final String? transcript;

  factory OpenAIResponseAudio.fromJson(Map<String, dynamic> json) {
    return OpenAIResponseAudio(
      id: json['id'] as String?,
      data: json['data'] as String?,
      transcript: json['transcript'] as String?,
    );
  }
}
