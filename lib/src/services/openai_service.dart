import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../client/client_config.dart';
import '../errors/error_mapper.dart';
import '../errors/mimo_exception.dart';
import '../models/common.dart';
import '../models/openai/openai_chunk.dart';
import '../models/openai/openai_request.dart';
import '../models/openai/openai_response.dart';
import '../transport/sse_parser.dart';

/// Service for the OpenAI-compatible chat completions endpoint.
class OpenAIService {
  OpenAIService({required MimoClientConfig config, http.Client? client})
      : _config = config,
        _client = client ?? http.Client();

  final MimoClientConfig _config;
  final http.Client _client;

  Map<String, String> get _headers =>
      _config.buildHeaders(format: MimoApiFormat.openai);

  /// Non-streaming chat completion.
  Future<OpenAIChatResponse> chat(OpenAIChatRequest request) async {
    final body = request.toJson();
    body['stream'] = false;

    final uri = Uri.parse('${_config.baseUrl}/v1/chat/completions');
    try {
      final response = await _client
          .post(uri, headers: _headers, body: jsonEncode(body))
          .timeout(_config.receiveTimeout);

      if (response.statusCode != 200) {
        throw ErrorMapper.fromResponse(response);
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return OpenAIChatResponse.fromJson(json);
    } on http.ClientException catch (e) {
      throw ErrorMapper.fromClientException(e);
    }
  }

  /// Streaming chat completion.
  Stream<OpenAIChunk> chatStream(OpenAIChatRequest request) async* {
    final body = request.toJson();
    body['stream'] = true;

    final uri = Uri.parse('${_config.baseUrl}/v1/chat/completions');
    final httpRequest = http.Request('POST', uri)
      ..headers.addAll(_headers)
      ..body = jsonEncode(body);

    try {
      final streamedResponse =
          await _client.send(httpRequest).timeout(_config.receiveTimeout);

      if (streamedResponse.statusCode != 200) {
        final body = await streamedResponse.stream.bytesToString();
        final fakeResponse = http.Response(body, streamedResponse.statusCode,
            headers: streamedResponse.headers);
        throw ErrorMapper.fromResponse(fakeResponse);
      }

      yield* OpenAISseParser.parse(streamedResponse.stream)
          .map((json) => OpenAIChunk.fromJson(json));
    } on http.ClientException catch (e) {
      throw ErrorMapper.fromClientException(e);
    }
  }

  /// Transcribes a single audio recording with MiMo ASR.
  Future<String> transcribe({
    required List<int> audio,
    AsrAudioFormat format = AsrAudioFormat.wav,
    AsrLanguage? language,
  }) async {
    final encodedLength = ((audio.length + 2) ~/ 3) * 4;
    if (audio.isEmpty || encodedLength > 10 * 1024 * 1024 ||
        audio.any((byte) => byte < 0 || byte > 255)) {
      throw ArgumentError('Expected nonempty audio bytes up to 10 MiB encoded.');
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
    final uri = Uri.parse('${_config.baseUrl}/v1/chat/completions');
    try {
      final response = await _client
          .post(uri, headers: _headers, body: jsonEncode(body))
          .timeout(_config.receiveTimeout);
      if (response.statusCode != 200) {
        // Providers may echo the recording in the error body.
        throw ErrorMapper.fromResponse(http.Response(
          'Transcription failed.',
          response.statusCode,
          headers: response.headers,
        ));
      }
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload case {
        'choices': [
          {'message': {'content': String text}},
          ...
        ]
      }) {
        return text;
      }
      throw const MimoException('Missing transcription text.');
    } on FormatException {
      throw const MimoException('Invalid transcription response.');
    } on http.ClientException {
      throw const MimoNetworkException('Transcription request failed.');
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

    final uri = Uri.parse('${_config.baseUrl}/v1/chat/completions');
    try {
      final response = await _client
          .post(uri, headers: _headers, body: jsonEncode(body))
          .timeout(_config.receiveTimeout);

      if (response.statusCode != 200) {
        throw ErrorMapper.fromResponse(response);
      }

      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload case {
        'choices': [
          {'message': {'audio': {'data': String data}}},
          ...
        ]
      }) {
        final bytes = base64Decode(data);
        if (bytes.isNotEmpty) return bytes;
      }
      throw const MimoException('Missing or empty speech audio.');
    } on FormatException {
      throw const MimoException('Invalid speech response.');
    } on http.ClientException catch (e) {
      throw ErrorMapper.fromClientException(e);
    }
  }

  void dispose() {
    _client.close();
  }
}
