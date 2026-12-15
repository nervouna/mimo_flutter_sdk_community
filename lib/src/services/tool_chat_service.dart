import 'dart:convert';

import '../errors/error_mapper.dart';
import '../errors/mimo_exception.dart';
import '../models/openai/openai_request.dart';
import '../models/openai/openai_response.dart';
import '../models/openai/openai_tool.dart';
import 'decoding.dart';
import 'mimo_http.dart';

/// Owns the wire history of one non-streaming tool conversation.
final class ToolChatService {
  ToolChatService(this._http, OpenAIChatRequest request)
      : _body = request.toJson();

  final MimoHttp _http;
  final Map<String, dynamic> _body;

  Future<OpenAIChoice> next(
      List<OpenAITool> tools, List<OpenAIMessage> results) async {
    _body['tools'] ??= [for (final tool in tools) tool.toJson()];
    final messages = _body['messages'] as List<Map<String, dynamic>>;
    messages.addAll(results.map((result) => result.toJson()));
    try {
      final response = await _http.post('/v1/chat/completions', _body,
          redactErrors: true);
      final (choice, original) = decodeReply<_ToolChoice>(
          response.bodyBytes, _decodeToolChoice, redact: true);
      messages.add(original);
      return choice;
    } on JsonUnsupportedObjectError {
      throw const MimoToolException('Tool request encoding failed.');
    } on MimoException catch (error) {
      throw ErrorMapper.forToolChat(error);
    }
  }
}

typedef _ToolChoice = (OpenAIChoice, Map<String, dynamic>);

// Keep the original assistant object for replay. The normal chat round trip
// drops fields such as name and explicit null content, and coerces indices.
_ToolChoice _decodeToolChoice(Map<String, dynamic> json) {
  final choices = OpenAIChatResponse.fromJson(json).choices;
  final index = choices.indexWhere((c) => c.index == 0);
  if (index < 0 || choices.lastIndexWhere((c) => c.index == 0) != index) {
    throw invalidResponse;
  }
  final raw = json['choices'][index];
  final original = raw['message'] as Map<String, dynamic>;
  final content = original['content'];
  if (raw['index'] is! int ||
      original['name'] is! String? ||
      (content != null && content is! String && content is! List) ||
      (content is List && content.any((part) => part['type'] != 'text'))) {
    throw invalidResponse;
  }
  return (choices[index], original);
}
