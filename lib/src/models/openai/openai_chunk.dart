import '../../utils/json_extractor.dart';
import 'openai_tool.dart';
import 'openai_response.dart';

/// OpenAI streaming chunk response.
class OpenAIChunk {
  const OpenAIChunk({
    required this.id,
    required this.object,
    required this.created,
    required this.model,
    required this.choices,
    this.usage,
  });

  final String id;
  final String object;
  final int created;
  final String model;
  final List<OpenAIChunkChoice> choices;
  final OpenAIUsage? usage;

  factory OpenAIChunk.fromJson(Map<String, dynamic> json) {
    return OpenAIChunk(
      id: JsonExtractor.string(json, 'id'),
      object: JsonExtractor.string(json, 'object'),
      created: JsonExtractor.integer(json, 'created'),
      model: JsonExtractor.string(json, 'model'),
      choices: JsonExtractor.list(json, 'choices')
          .map((e) =>
              OpenAIChunkChoice.fromJson(e as Map<String, dynamic>))
          .toList(),
      usage: json['usage'] != null
          ? OpenAIUsage.fromJson(json['usage'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// Plain text access for chat streams, as in `client.chatStream(request).textDeltas()`.
extension OpenAITextDeltas on Stream<OpenAIChunk> {
  /// Emits nonempty content fragments from choice index zero as they arrive.
  /// Preserves whitespace, stream errors and cancellation. Reasoning, tool
  /// calls, audio and usage metadata contribute no text.
  ///
  /// ```dart
  /// await for (final part in client.chatStream(request).textDeltas()) {
  ///   print(part);
  /// }
  /// ```
  Stream<String> textDeltas() => expand((chunk) sync* {
        for (final choice in chunk.choices) {
          if (choice.index != 0) continue;
          final content = choice.delta.content;
          if (content != null && content.isNotEmpty) yield content;
        }
      });
}

/// A choice in a streaming chunk.
class OpenAIChunkChoice {
  const OpenAIChunkChoice({
    required this.index,
    required this.delta,
    this.finishReason,
  });

  final int index;
  final OpenAIDelta delta;
  final String? finishReason;

  factory OpenAIChunkChoice.fromJson(Map<String, dynamic> json) {
    return OpenAIChunkChoice(
      index: JsonExtractor.integer(json, 'index'),
      delta: OpenAIDelta.fromJson(
          JsonExtractor.map(json, 'delta')),
      finishReason: json['finish_reason'] as String?,
    );
  }
}

/// Delta in a streaming chunk.
class OpenAIDelta {
  const OpenAIDelta({
    this.role,
    this.content,
    this.reasoningContent,
    this.toolCalls,
    this.toolCallDeltas,
    this.audio,
  });

  final String? role;
  final String? content;

  /// Thinking mode: chain-of-thought token.
  final String? reasoningContent;

  /// Legacy view of entries with all call fields in this event. Even when
  /// present, the arguments string can be a fragment of a longer JSON value.
  final List<OpenAIToolCall>? toolCalls;

  /// All streamed entries, including complete calls, in wire order.
  /// Feed these to one [OpenAIToolCallAccumulator] per choice index.
  final List<OpenAIToolCallDelta>? toolCallDeltas;

  /// TTS audio delta.
  final OpenAIDeltaAudio? audio;

  factory OpenAIDelta.fromJson(Map<String, dynamic> json) {
    List<OpenAIToolCall>? toolCalls;
    List<OpenAIToolCallDelta>? toolCallDeltas;
    final entries = json['tool_calls'];
    if (entries != null) {
      if (entries is! List) {
        throw const FormatException('Expected an array for tool_calls.');
      }
      toolCalls = [];
      toolCallDeltas = [];
      for (var i = 0; i < entries.length; i++) {
        final entry = entries[i];
        if (entry is! Map<String, dynamic>) {
          throw const FormatException('Expected a tool call object.');
        }
        final part = OpenAIToolCallDelta.fromJson(entry, position: i);
        toolCallDeltas.add(part);
        if (part.id != null &&
            part.type != null &&
            part.name != null &&
            part.arguments != null) {
          toolCalls.add(OpenAIToolCall.fromJson(entry));
        }
      }
    }
    return OpenAIDelta(
      role: json['role'] as String?,
      content: json['content'] as String?,
      reasoningContent: json['reasoning_content'] as String?,
      toolCalls: toolCalls,
      toolCallDeltas: toolCallDeltas,
      audio: json['audio'] != null
          ? OpenAIDeltaAudio.fromJson(
              json['audio'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// Audio delta in streaming TTS responses.
class OpenAIDeltaAudio {
  const OpenAIDeltaAudio({this.id, this.data, this.transcript});

  final String? id;
  final String? data;
  final String? transcript;

  factory OpenAIDeltaAudio.fromJson(Map<String, dynamic> json) {
    return OpenAIDeltaAudio(
      id: json['id'] as String?,
      data: json['data'] as String?,
      transcript: json['transcript'] as String?,
    );
  }
}
