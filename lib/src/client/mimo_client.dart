import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../errors/mimo_exception.dart';
import '../models/anthropic/anthropic_chunk.dart';
import '../models/anthropic/anthropic_request.dart';
import '../models/anthropic/anthropic_response.dart';
import '../models/common.dart';
import '../models/openai/openai_chunk.dart';
import '../models/openai/openai_request.dart';
import '../models/openai/openai_response.dart';
import '../models/openai/openai_tool.dart';
import '../models/openai/responses.dart';
import '../services/anthropic_service.dart';
import '../services/mimo_http.dart';
import '../services/openai_service.dart';
import '../services/responses_service.dart';
import '../services/tool_chat_service.dart';
import 'client_config.dart';

part 'chat_session.dart';
part 'generate_object.dart';
part 'tool_execution.dart';

/// Unified client for the Xiaomi MIMO LLM API.
///
/// Supports both OpenAI-compatible and Anthropic-compatible endpoints.
///
/// ```dart
/// final client = MimoClient(config: MimoClientConfig(apiKey: 'your-key'));
///
/// // OpenAI format
/// final response = await client.chat(OpenAIChatRequest(
///   model: 'mimo-v2.6-pro',
///   messages: [OpenAIMessage.user('Hello')],
/// ));
///
/// // Anthropic format
/// final message = await client.messages(AnthropicMessagesRequest(
///   model: 'mimo-v2.6-pro',
///   maxTokens: 1024,
///   messages: [AnthropicMessage.user('Hello')],
/// ));
/// client.dispose();
/// ```
class MimoClient {
  /// Uses [httpClient] in preference to any transport supplied in [config].
  ///
  /// By default [dispose] closes the selected transport. Set [closeHttpClient]
  /// to false for a shared transport supplied at either injection site. Its
  /// owner must close it after all users finish. A transport created by the
  /// SDK is always closed on disposal.
  ///
  /// ```dart
  /// final client = MimoClient(
  ///   config: config,
  ///   httpClient: sharedClient,
  ///   closeHttpClient: false,
  /// );
  /// try {
  ///   await client.chat(request);
  /// } finally {
  ///   client.dispose();
  /// }
  /// ```
  MimoClient({
    required MimoClientConfig config,
    http.Client? httpClient,
    bool closeHttpClient = true,
  })  : _config = config,
        _http = MimoHttp(
          config: config,
          client: httpClient,
          closeHttpClient: closeHttpClient,
        );

  /// Creates a client with default settings. A blank [apiKey] throws
  /// [ArgumentError].
  ///
  /// ```dart
  /// final client = MimoClient.withApiKey(apiKey);
  /// try {
  ///   print(await client.generateText('What is a lunar eclipse?'));
  /// } finally {
  ///   client.dispose();
  /// }
  /// ```
  factory MimoClient.withApiKey(String apiKey) {
    if (apiKey.trim().isEmpty) throw ArgumentError('apiKey cannot be blank.');
    return MimoClient(config: MimoClientConfig(apiKey: apiKey));
  }

  final MimoClientConfig _config;
  final MimoHttp _http;
  late final _openaiService = OpenAIService.withHttp(_http);
  late final _responsesService = ResponsesService(_http);
  late final _anthropicService = AnthropicService.withHttp(_http);

  /// The client configuration.
  MimoClientConfig get config => _config;

  // ─── OpenAI-compatible endpoints ────────────────────────────────────

  /// Starts an independent text conversation with [generateText] defaults.
  ///
  /// A nonblank [model] overrides [MimoModel.mimoV26Flash]. The [system]
  /// prompt, when supplied, precedes the history once per request. Both
  /// [maxCompletionTokens] and [maxHistoryTurns] must be positive if set.
  /// By default the session retains all completed turns in memory.
  ///
  /// Keep this client open while using the session. See [ChatSession] for
  /// how to manage sensitive history, concurrent sends and cancellation.
  ChatSession startChat({
    String? model,
    String? system,
    double? temperature,
    int? maxCompletionTokens,
    int? maxHistoryTurns,
  }) {
    if (model != null && model.trim().isEmpty) {
      throw ArgumentError('model cannot be blank.');
    }
    if (maxCompletionTokens != null && maxCompletionTokens <= 0) {
      throw ArgumentError.value(maxCompletionTokens, 'maxCompletionTokens');
    }
    if (maxHistoryTurns != null && maxHistoryTurns <= 0) {
      throw ArgumentError.value(maxHistoryTurns, 'maxHistoryTurns');
    }
    return ChatSession._(
      this,
      model: model ?? MimoModel.mimoV26Flash.id,
      system: system,
      temperature: temperature,
      maxCompletionTokens: maxCompletionTokens,
      maxHistoryTurns: maxHistoryTurns,
    );
  }

  /// Returns plain text from choice zero, using [MimoModel.mimoV26Flash]
  /// unless a custom [model] ID is supplied. An optional [system] message
  /// precedes the user [prompt]. Blank prompts or model IDs throw [ArgumentError].
  /// Throws [MimoInvalidResponseException] if there is no nonempty text.
  ///
  /// A nonempty [tools] list opts into sequential local execution. Each
  /// model request counts as one step, including the first and final requests.
  /// [maxSteps] must be positive and defaults to 5. Each run allows at most
  /// 32 callbacks. Invalid registrations throw [ArgumentError] before sending.
  /// With tools, choice zero must be an assistant reply without a nonblank
  /// refusal, finished with `tool_calls` for calls or `stop` for final text.
  ///
  /// Invalid replies or calls throw [MimoInvalidResponseException]. If a
  /// batch exceeds the remaining callback budget or lacks a follow-up step,
  /// [MimoToolException] is thrown. Neither case invokes any of that batch.
  /// Callback and result encoding failures throw [MimoToolException] and skip
  /// later calls. Earlier calls and the failing call may have side effects.
  /// Nothing rolls back completed rounds, even on a later API failure,
  /// invalid response or budget limit. See [MimoTool] before enabling tools.
  ///
  /// ```dart
  /// final answer = await client.generateText('Why is the sky blue?',
  ///     system: 'Answer in one sentence.', maxCompletionTokens: 80);
  /// ```
  Future<String> generateText(
    String prompt, {
    String? model,
    String? system,
    double? temperature,
    int? maxCompletionTokens,
    List<MimoTool> tools = const [],
    int maxSteps = 5,
  }) async {
    if (maxSteps <= 0) throw ArgumentError('maxSteps must be positive.');
    final request = _textRequest(
      prompt,
      model: model,
      system: system,
      temperature: temperature,
      maxCompletionTokens: maxCompletionTokens,
    );
    if (tools.isNotEmpty) {
      return _generateWithTools(
          ToolChatService(_http, request), tools, maxSteps);
    }
    final response = await chat(request);
    return response.text ??
        (throw const MimoInvalidResponseException(
          'Chat choice 0 has no plain text content.',
        ));
  }

  /// Requests one JSON object with the defaults and validation of [generateText].
  /// A separate system message requests JSON, preserving [system] and [prompt].
  ///
  /// Choice zero must be an assistant message without a nonblank refusal
  /// or tool calls. Missing, truncated, fenced, malformed or non-object text in
  /// choice zero throws [MimoInvalidResponseException] without response text.
  /// Calls [fromJson] exactly once on a valid object. Errors from [chat] and
  /// [fromJson] propagate unchanged.
  ///
  /// ```dart
  /// final city = await client.generateObject<String>(
  ///   prompt: 'Give the capital of Japan in a field named city.',
  ///   fromJson: (json) => json['city'] as String,
  /// );
  /// ```
  Future<T> generateObject<T>({
    required String prompt,
    required T Function(Map<String, dynamic>) fromJson,
    String? model,
    String? system,
    double? temperature,
    int? maxCompletionTokens,
  }) async {
    final response = await chat(_textRequest(
      prompt,
      model: model,
      system: system,
      temperature: temperature,
      maxCompletionTokens: maxCompletionTokens,
      jsonObject: true,
    ));
    return fromJson(_parseObject(response));
  }

  /// Streams plain text fragments from choice zero with the same text
  /// defaults as [generateText]. Tools remain manual via [chatStream].
  /// Blank prompts or model IDs throw
  /// [ArgumentError] immediately. A text-free response emits no fragments.
  ///
  /// ```dart
  /// await for (final part in client.streamText('Tell a story', temperature: 0.7)) {
  ///   print(part);
  /// }
  /// ```
  Stream<String> streamText(
    String prompt, {
    String? model,
    String? system,
    double? temperature,
    int? maxCompletionTokens,
  }) {
    return chatStream(_textRequest(
      prompt,
      model: model,
      system: system,
      temperature: temperature,
      maxCompletionTokens: maxCompletionTokens,
    )).textDeltas();
  }

  OpenAIChatRequest _textRequest(
    String prompt, {
    List<OpenAIMessage> history = const [],
    bool jsonObject = false,
    required String? model,
    required String? system,
    required double? temperature,
    required int? maxCompletionTokens,
  }) {
    if (prompt.trim().isEmpty) throw ArgumentError('prompt cannot be blank.');
    if (model != null && model.trim().isEmpty) {
      throw ArgumentError('model cannot be blank.');
    }
    return OpenAIChatRequest(
      model: model ?? MimoModel.mimoV26Flash.id,
      messages: [
        if (system != null) OpenAIMessage.system(system),
        if (jsonObject) OpenAIMessage.system('Return exactly one JSON object.'),
        ...history,
        OpenAIMessage.user(prompt),
      ],
      responseFormat:
          jsonObject ? const OpenAIResponseFormat.jsonObject() : null,
      temperature: temperature,
      maxCompletionTokens: maxCompletionTokens,
    );
  }

  /// Non-streaming chat completion (OpenAI format).
  Future<OpenAIChatResponse> chat(OpenAIChatRequest request) {
    return _openaiService.chat(request);
  }

  /// Streaming chat completion (OpenAI format).
  Stream<OpenAIChunk> chatStream(OpenAIChatRequest request) {
    return _openaiService.chatStream(request);
  }

  /// Generate a Responses API result with text and tool outputs.
  Future<ResponsesResult> responses(ResponsesRequest request) =>
      _responsesService.responses(request);

  /// Stream Responses API events as they arrive.
  Stream<ResponsesEvent> responsesStream(ResponsesRequest request) =>
      _responsesService.responsesStream(request);

  /// Transcribes WAV or MP3 bytes up to 10 MiB after base64 encoding.
  Future<String> transcribe({
    required List<int> audio,
    AsrAudioFormat format = AsrAudioFormat.wav,
    AsrLanguage? language,
  }) {
    return _openaiService.transcribe(
      audio: audio,
      format: format,
      language: language,
    );
  }

  /// Synthesizes [input] with optional style [instructions].
  /// A nonblank [voiceId] takes precedence over [voice].
  /// A supplied [modelId] overrides [model] and must be nonblank.
  ///
  /// ```dart
  /// final bytes = await client.tts(input: 'Hello', modelId: speechModelId);
  /// ```
  Future<List<int>> tts({
    required String input,
    MimoModel model = MimoModel.mimoV25Tts,
    String? modelId,
    String? voiceId,
    String? instructions,
    TtsVoice voice = TtsVoice.mimoDefault,
    TtsAudioFormat format = TtsAudioFormat.wav,
  }) async {
    if (modelId != null && modelId.trim().isEmpty) {
      throw ArgumentError('modelId cannot be blank.');
    }
    return _openaiService.tts(
      model: modelId ?? model.id,
      input: input,
      voice: voice.value,
      voiceId: voiceId,
      instructions: instructions,
      format: format.value,
    );
  }

  // ─── Anthropic-compatible endpoints ────────────────────────────────

  /// Non-streaming messages completion (Anthropic format).
  Future<AnthropicMessagesResponse> messages(AnthropicMessagesRequest request) {
    return _anthropicService.messages(request);
  }

  /// Streaming messages completion (Anthropic format).
  Stream<AnthropicStreamEvent> messagesStream(
      AnthropicMessagesRequest request) {
    return _anthropicService.messagesStream(request);
  }

  // ─── Lifecycle ─────────────────────────────────────────────────────

  /// Prevents further sends and closes the transport if owned by this client.
  /// Safe to call more than once, including when sharing a transport.
  void dispose() {
    _http.dispose();
  }
}
