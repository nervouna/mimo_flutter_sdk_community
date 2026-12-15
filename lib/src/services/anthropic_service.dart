import 'dart:async';

import 'package:http/http.dart' as http;

import '../client/client_config.dart';
import '../models/anthropic/anthropic_chunk.dart';
import '../models/common.dart';
import '../models/anthropic/anthropic_request.dart';
import '../models/anthropic/anthropic_response.dart';
import 'decoding.dart';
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
    return decodeReply(response.bodyBytes, (json) {
      _checkContent(json);
      return AnthropicMessagesResponse.fromJson(json);
    });
  }

  /// Streaming messages completion.
  Stream<AnthropicStreamEvent> messagesStream(
      AnthropicMessagesRequest request) {
    final body = request.toJson();
    body['stream'] = true;

    final bytes = _http.stream(_path, body, format: MimoApiFormat.anthropic);
    return decodeEvents(bytes, (json, _) {
      if (json['type'] == 'message_start') {
        _checkContent(json['message'] as Map<String, dynamic>);
      } else if (json['type'] == 'content_block_start') {
        _checkBlock(json['content_block']);
      }
      return AnthropicStreamEvent.fromJson(json);
    });
  }

  static void _checkContent(Map<String, dynamic> message) {
    final content = message['content'];
    if (content is! List) throw invalidResponse;
    content.forEach(_checkBlock);
  }

  static void _checkBlock(Object? block) {
    if (block case {'type': 'tool_result', 'content': final content}) {
      if (content is List) {
        content.forEach(_checkBlock);
      } else if (content != null && content is! String) {
        throw invalidResponse;
      }
    }
  }

  void dispose() {
    _http.dispose();
  }
}
