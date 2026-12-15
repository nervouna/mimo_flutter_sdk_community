import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../client/client_config.dart';
import '../models/anthropic/anthropic_chunk.dart';
import '../models/common.dart';
import '../models/anthropic/anthropic_request.dart';
import '../models/anthropic/anthropic_response.dart';
import '../transport/sse_parser.dart';
import 'mimo_http.dart';

/// Service for the Anthropic-compatible messages endpoint.
class AnthropicService {
  AnthropicService({required MimoClientConfig config, http.Client? client})
      : _http = MimoHttp(config: config, client: client);

  AnthropicService.withHttp(this._http);
  final MimoHttp _http;
  static const _path = '/anthropic/v1/messages';

  /// Non-streaming messages completion.
  Future<AnthropicMessagesResponse> messages(
      AnthropicMessagesRequest request) async {
    final body = request.toJson();
    body['stream'] = false;

    final response =
        await _http.post(_path, body, format: MimoApiFormat.anthropic);
    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return AnthropicMessagesResponse.fromJson(json);
  }

  /// Streaming messages completion.
  Stream<AnthropicStreamEvent> messagesStream(
      AnthropicMessagesRequest request) {
    final body = request.toJson();
    body['stream'] = true;

    final bytes = _http.stream(_path, body, format: MimoApiFormat.anthropic);
    return AnthropicSseParser.parse(bytes)
        .map((data) => AnthropicStreamEvent.fromJson(data.json));
  }

  void dispose() {
    _http.dispose();
  }
}
