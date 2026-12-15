import 'dart:convert';
import 'dart:typed_data';

import '../../utils/json_extractor.dart';
import 'openai_request.dart';
import 'openai_response.dart';
import 'openai_tool.dart';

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

  /// Changes for this event. A trailing usage report can have no choices.
  final List<OpenAIChunkChoice> choices;

  /// Token counts if included in this event. A null value says nothing
  /// about earlier or later usage reports.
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

/// Plain text and complete responses from chat streams.
extension OpenAITextDeltas on Stream<OpenAIChunk> {
  /// Consumes this stream once, including trailing usage, until it closes.
  ///
  /// Cancels on the first error and propagates upstream errors unchanged.
  /// See [OpenAIChatAccumulator] for validation, audio limits and how to
  /// display text while collecting a response.
  ///
  /// ```dart
  /// final response = await client.chatStream(request).collect();
  /// print(response.usage?.totalTokens);
  /// ```
  Future<OpenAIChatResponse> collect() async {
    final chat = OpenAIChatAccumulator();
    await forEach(chat.add);
    return chat.finish();
  }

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

/// Assembles one chat response while the caller processes live deltas.
///
/// Pass every chunk to [add] in order, including role-only and usage-only
/// chunks. Call [finish] once after normal stream completion. Discard the
/// accumulator on any error and use a fresh one for each stream.
///
/// ```dart
/// final chat = OpenAIChatAccumulator();
/// await for (final chunk in client.chatStream(request)) {
///   chat.add(chunk);
///   for (final choice in chunk.choices) {
///     if (choice.index == 0 && choice.delta.content != null) {
///       print(choice.delta.content);
///     }
///   }
/// }
/// final response = chat.finish();
/// ```
///
/// [OpenAIChatResponse.audio] is response-wide, so audio requires a single
/// choice. Each data fragment must be independently decodable as base64.
/// The decoded bytes are joined and encoded once. Transcripts are appended
/// verbatim. Splitting a base64 token across events is unsupported.
class OpenAIChatAccumulator {
  OpenAIChunk? _first;
  OpenAIUsage? _usage;
  final _choices = <int, _PendingChoice>{};
  _PendingAudio? _audio;
  bool _closed = false;

  /// Adds a chunk, retaining the last non-null usage.
  ///
  /// Uses [OpenAIDelta.toolCallDeltas] when present. For legacy deltas,
  /// [OpenAIDelta.toolCalls] positions serve as tool indexes within a choice.
  ///
  /// Throws [StateError] for blank response IDs or models, inconsistent
  /// metadata, negative choice indexes, updates after a choice finishes,
  /// multi-choice audio or a closed accumulator. Malformed audio data
  /// throws [FormatException].
  void add(OpenAIChunk chunk) {
    if (_closed) throw StateError('Chat accumulator is closed.');
    try {
      if (chunk.id.trim().isEmpty || chunk.model.trim().isEmpty) {
        throw StateError('Missing chat response ID or model.');
      }
      final first = _first ??= chunk;
      if (chunk.id != first.id ||
          chunk.model != first.model ||
          chunk.created != first.created ||
          chunk.object != first.object) {
        throw StateError('Conflicting chat response metadata.');
      }
      _usage = chunk.usage ?? _usage;
      for (final choice in chunk.choices) {
        if (choice.index < 0) throw StateError('Negative choice index.');
        final pending = _choices.putIfAbsent(choice.index, _PendingChoice.new);
        final audio = choice.delta.audio;
        if (_choices.length > 1 && (audio != null || _audio != null)) {
          throw StateError('Audio requires a single chat choice.');
        }
        pending.add(choice);
        if (audio != null) (_audio ??= _PendingAudio()).add(audio);
      }
    } catch (_) {
      _closed = true;
      rethrow;
    }
  }

  /// Closes this accumulator and returns choices in ascending index order.
  ///
  /// Converts `chat.completion.chunk` to `chat.completion` and preserves
  /// other object names. An omitted role defaults to `assistant`. Missing
  /// text and reasoning remain null, distinct from explicit empty strings.
  /// Tool arguments are assembled without parsing their JSON. Use
  /// [OpenAIToolCallFunction.parseArguments] for validation.
  ///
  /// Throws [StateError] if already closed, if there are no choices, or if
  /// any choice lacks a nonblank finish reason or has incomplete tool calls.
  /// A `tool_calls` finish reason requires at least one call.
  OpenAIChatResponse finish() {
    if (_closed) throw StateError('Chat accumulator is closed.');
    _closed = true;
    final first = _first;
    if (first == null || _choices.isEmpty) {
      throw StateError('No chat choices received.');
    }
    final indexes = _choices.keys.toList()..sort();
    return OpenAIChatResponse(
      id: first.id,
      object: first.object == 'chat.completion.chunk'
          ? 'chat.completion'
          : first.object,
      created: first.created,
      model: first.model,
      choices: [for (final index in indexes) _choices[index]!.finish(index)],
      usage: _usage,
      audio: _audio?.finish(),
    );
  }
}

class _PendingChoice {
  String? role;
  String? finishReason;
  StringBuffer? content;
  StringBuffer? reasoning;
  OpenAIToolCallAccumulator? tools;

  void add(OpenAIChunkChoice choice) {
    if (finishReason != null) {
      throw StateError('Choice ${choice.index} already finished.');
    }
    final delta = choice.delta;
    if (role != null && delta.role != null && role != delta.role) {
      throw StateError('Conflicting role for choice ${choice.index}.');
    }
    role ??= delta.role;
    finishReason = choice.finishReason;
    if (delta.content != null) (content ??= StringBuffer()).write(delta.content);
    if (delta.reasoningContent != null) {
      (reasoning ??= StringBuffer()).write(delta.reasoningContent);
    }

    // Parsed deltas already include the complete calls in the legacy view.
    final parts = delta.toolCallDeltas;
    final legacy = delta.toolCalls;
    if (parts != null) {
      parts.forEach((tools ??= OpenAIToolCallAccumulator()).add);
    } else if (legacy != null) {
      final calls = tools ??= OpenAIToolCallAccumulator();
      for (var i = 0; i < legacy.length; i++) {
        final call = legacy[i];
        calls.add(OpenAIToolCallDelta(
          index: i,
          id: call.id,
          type: call.type,
          name: call.function.name,
          arguments: call.function.arguments,
        ));
      }
    }
  }

  OpenAIChoice finish(int index) {
    if (finishReason == null || finishReason!.trim().isEmpty) {
      throw StateError('Missing finish reason for choice $index.');
    }
    final calls = tools?.finish();
    if (finishReason == 'tool_calls' && (calls == null || calls.isEmpty)) {
      throw StateError('Missing tool calls for choice $index.');
    }
    return OpenAIChoice(
      index: index,
      finishReason: finishReason,
      message: OpenAIMessage(
        role: role ?? 'assistant',
        content: content?.toString(),
        reasoningContent: reasoning?.toString(),
        toolCalls: calls,
      ),
    );
  }
}

class _PendingAudio {
  String? id;
  BytesBuilder? bytes;
  StringBuffer? transcript;

  void add(OpenAIDeltaAudio audio) {
    if (id != null && audio.id != null && id != audio.id) {
      throw StateError('Conflicting audio IDs.');
    }
    id ??= audio.id;
    if (audio.transcript != null) {
      (transcript ??= StringBuffer()).write(audio.transcript);
    }
    final data = audio.data;
    if (data != null) {
      try {
        (bytes ??= BytesBuilder(copy: false)).add(base64Decode(data));
      } on FormatException {
        throw const FormatException('Invalid base64 audio fragment.');
      }
    }
  }

  OpenAIResponseAudio finish() => OpenAIResponseAudio(
        id: id,
        data: bytes == null ? null : base64Encode(bytes!.takeBytes()),
        transcript: transcript?.toString(),
      );
}

/// A choice in a streaming chunk.
class OpenAIChunkChoice {
  const OpenAIChunkChoice({
    required this.index,
    required this.delta,
    this.finishReason,
  });

  /// Groups updates to the same choice even when alternatives interleave.
  final int index;

  /// Incremental fields for this choice. Process them even when this event
  /// also carries a finish reason.
  final OpenAIDelta delta;

  /// Null until a reason is supplied for this choice. A reason ends that
  /// choice for [OpenAIChatAccumulator]. Continue reading other choices and
  /// trailing usage. A collected `length` result can be incomplete.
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

  /// Role when supplied. A role-only event can precede any text.
  final String? role;

  /// Text fragment to append verbatim, preserving whitespace. Null if the
  /// event has no text for this choice.
  final String? content;

  /// Reasoning fragment. Keep it private and separate from [content].
  final String? reasoningContent;

  /// Legacy view of entries with all call fields in this event. Even when
  /// present, the arguments string can be a fragment of a longer JSON value.
  final List<OpenAIToolCall>? toolCalls;

  /// All streamed entries, including complete calls, in wire order.
  /// Feed these to one [OpenAIToolCallAccumulator] per choice index.
  final List<OpenAIToolCallDelta>? toolCallDeltas;

  /// Audio fragment. [OpenAIChatAccumulator] supports audio for one choice.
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

  /// Each fragment must decode independently as Base64 when collecting.
  /// Join decoded bytes to avoid padding between fragments.
  final String? data;

  /// Transcript fragment appended in arrival order, separately from audio.
  final String? transcript;

  factory OpenAIDeltaAudio.fromJson(Map<String, dynamic> json) {
    return OpenAIDeltaAudio(
      id: json['id'] as String?,
      data: json['data'] as String?,
      transcript: json['transcript'] as String?,
    );
  }
}
