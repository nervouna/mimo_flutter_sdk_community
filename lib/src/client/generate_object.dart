part of 'mimo_client.dart';

Map<String, dynamic> _parseObject(OpenAIChatResponse response) {
  const invalid = MimoInvalidResponseException(
    'Chat choice 0 did not return a complete JSON object.',
  );
  for (final choice in response.choices) {
    if (choice.index != 0) continue;
    final message = choice.message;
    final content = message.content;
    final finish = choice.finishReason;
    if (message.role != 'assistant' ||
        message.refusal?.trim().isNotEmpty == true ||
        message.toolCalls?.isNotEmpty == true ||
        content is! String ||
        (finish != null && finish != 'stop')) {
      throw invalid;
    }
    try {
      final value = jsonDecode(content);
      if (value is Map<String, dynamic>) return value;
    } on FormatException {
      // FormatException can include the original response text.
      throw invalid;
    }
    throw invalid;
  }
  throw invalid;
}
