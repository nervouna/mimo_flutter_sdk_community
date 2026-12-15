import 'dart:async';

import 'package:http/http.dart' as http;

import '../models/anthropic/anthropic_chunk.dart';
import '../models/anthropic/anthropic_request.dart';
import '../models/anthropic/anthropic_response.dart';
import '../models/common.dart';
import '../models/openai/openai_chunk.dart';
import '../models/openai/openai_request.dart';
import '../models/openai/openai_response.dart';
import '../models/openai/responses.dart';
import '../services/anthropic_service.dart';
import '../services/mimo_http.dart';
import '../services/openai_service.dart';
import '../services/responses_service.dart';
import 'client_config.dart';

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
/// final response = await client.messages(AnthropicMessagesRequest(
///   model: 'mimo-v2.6-pro',
///   maxTokens: 1024,
///   messages: [AnthropicMessage.user('Hello')],
/// ));
/// ```
class MimoClient {
  MimoClient({required MimoClientConfig config, http.Client? httpClient})
      : _config = config,
        _http = MimoHttp(config: config, client: httpClient);

  final MimoClientConfig _config;
  final MimoHttp _http;
  late final _openaiService = OpenAIService.withHttp(_http);
  late final _responsesService = ResponsesService(_http);
  late final _anthropicService = AnthropicService.withHttp(_http);

  /// The client configuration.
  MimoClientConfig get config => _config;

  // ─── OpenAI-compatible endpoints ────────────────────────────────────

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
  Future<List<int>> tts({
    required String input,
    MimoModel model = MimoModel.mimoV25Tts,
    String? voiceId,
    String? instructions,
    TtsVoice voice = TtsVoice.mimoDefault,
    TtsAudioFormat format = TtsAudioFormat.wav,
  }) {
    return _openaiService.tts(
      model: model.id,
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
  Stream<AnthropicStreamEvent> messagesStream(AnthropicMessagesRequest request) {
    return _anthropicService.messagesStream(request);
  }

  // ─── Lifecycle ─────────────────────────────────────────────────────

  /// Close the underlying HTTP client.
  void dispose() {
    _http.dispose();
  }
}
