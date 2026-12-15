import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../client/client_config.dart';
import '../errors/mimo_exception.dart';
import '../models/common.dart';
import '../models/openai/openai_chunk.dart';
import '../models/openai/openai_request.dart';
import '../models/openai/openai_response.dart';
import '../transport/sse_parser.dart';
import 'mimo_http.dart';

/// Service for the OpenAI-compatible chat completions endpoint.
class OpenAIService {
  OpenAIService({required MimoClientConfig config, http.Client? client})
      : _http = MimoHttp(config: config, client: client);

  OpenAIService.withHttp(this._http);
  final MimoHttp _http;
  static const _path = '/v1/chat/completions';

  /// Non-streaming chat completion.
  Future<OpenAIChatResponse> chat(OpenAIChatRequest request) async {
    final body = request.toJson();
    body['stream'] = false;

    final response = await _http.post(_path, body);
    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return OpenAIChatResponse.fromJson(json);
  }

  /// Streaming chat completion.
  Stream<OpenAIChunk> chatStream(OpenAIChatRequest request) {
    final body = request.toJson();
    body['stream'] = true;

    final bytes = _http.stream(_path, body);
    return OpenAISseParser.parse(bytes)
        .map((json) => OpenAIChunk.fromJson(json));
  }

  /// Transcribes a single audio recording with MiMo ASR.
  Future<String> transcribe({
    required List<int> audio,
    AsrAudioFormat format = AsrAudioFormat.wav,
    AsrLanguage? language,
  }) async {
    final encodedLength = ((audio.length + 2) ~/ 3) * 4;
    if (audio.isEmpty ||
        encodedLength > 10 * 1024 * 1024 ||
        audio.any((byte) => byte < 0 || byte > 255)) {
      throw ArgumentError(
          'Expected nonempty audio bytes up to 10 MiB encoded.');
    }
    final data = 'data:${format.mimeType};base64,${base64Encode(audio)}';
    final body = {
      'model': MimoModel.mimoV25Asr.id,
      'messages': [
        {
          'role': 'user',
          'content': [
            {
              'type': 'input_audio',
              'input_audio': {'data': data},
            },
          ],
        },
      ],
      if (language != null) 'asr_options': {'language': language.name},
    };
    final response = await _http.post(_path, body, redactErrors: true);
    try {
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload
          case {'choices': [{'message': {'content': String text}}, ...]}) {
        return text;
      }
      throw const MimoException('Missing transcription text.');
    } on FormatException {
      throw const MimoException('Invalid transcription response.');
    }
  }

  /// Text-to-speech: returns audio bytes (wav/pcm16).
  Future<List<int>> tts({
    required String model,
    required String input,
    String voice = 'mimo_default',
    String? voiceId,
    String? instructions,
    String format = 'wav',
  }) async {
    if (voiceId != null && voiceId.trim().isEmpty) {
      throw ArgumentError('voiceId cannot be blank.');
    }
    if (instructions != null && instructions.trim().isEmpty) {
      throw ArgumentError('instructions cannot be blank.');
    }
    final body = {
      'model': model,
      'messages': [
        if (instructions != null) {'role': 'user', 'content': instructions},
        {'role': 'assistant', 'content': input},
      ],
      'audio': {'format': format, 'voice': voiceId ?? voice},
    };

    final response = await _http.post(_path, body);
    try {
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload
          case {
            'choices': [{'message': {'audio': {'data': String data}}}, ...]
          }) {
        final bytes = base64Decode(data);
        if (bytes.isNotEmpty) return bytes;
      }
      throw const MimoException('Missing or empty speech audio.');
    } on FormatException {
      throw const MimoException('Invalid speech response.');
    }
  }

  void dispose() {
    _http.dispose();
  }
}
