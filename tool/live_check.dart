import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'asr_diagnostics.dart';

// Set MIMO_API_KEY and MIMO_BASE_URL, then run dart tool/live_check.dart.
// Add --asr-diagnostics [--samples=N] for speech only (1–10, default 4).
// Each diagnostic sample may incur charges for one TTS and two ASR calls.
Future<void> main(List<String> args) async {
  final int? samples;
  try {
    samples = parseSamples(args);
  } on FormatException {
    stderr.writeln(
        'Usage: dart tool/live_check.dart [--asr-diagnostics [--samples=1..10]]');
    exitCode = 64;
    return;
  }
  final key = Platform.environment['MIMO_API_KEY']?.trim() ?? '';
  final base = Platform.environment['MIMO_BASE_URL']?.trim() ?? '';
  if (key.isEmpty || base.isEmpty) {
    stdout.writeln('SKIP: configure MIMO_API_KEY and MIMO_BASE_URL.');
    return;
  }
  final uri = Uri.tryParse(base);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.authority.contains('@') ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    stderr.writeln('FAIL: MIMO_BASE_URL must be an HTTPS origin.');
    exitCode = 1;
    return;
  }

  final client = MimoClient(
    config: MimoClientConfig(apiKey: key, baseUrl: uri.origin),
  );
  const model = 'mimo-v2.6-flash';
  const prompt = 'Reply OK.';
  try {
    if (samples == null) {
      await check('OpenAI', () async {
        final reply = await client.chat(OpenAIChatRequest(
          model: model,
          messages: [OpenAIMessage.user(prompt)],
          thinking: const OpenAIThinkingConfig.disabled(),
          maxCompletionTokens: 16,
        ));
        final text = reply.choices.first.message.content;
        return text is String && text.trim().isNotEmpty;
      });
      await check('Anthropic', () async {
        final reply = await client.messages(AnthropicMessagesRequest(
          model: model,
          messages: [AnthropicMessage.user(prompt)],
          thinking: const AnthropicThinkingConfig.disabled(),
          maxTokens: 16,
        ));
        return reply.content
            .whereType<AnthropicTextContent>()
            .any((block) => block.text.trim().isNotEmpty);
      });
      final request = ResponsesRequest(
        model: model,
        input: prompt,
        reasoningEffort: 'none',
        maxOutputTokens: 16,
      );
      await check('Responses', () async {
        final reply = await client.responses(request);
        return reply.outputText.trim().isNotEmpty;
      });
      await check('Responses stream', () async {
        final text = StringBuffer();
        await for (final event in client.responsesStream(request)) {
          if (event.type == 'response.output_text.delta') {
            text.write(event.delta ?? '');
          }
        }
        return text.toString().trim().isNotEmpty;
      });
    }
    final speechStatus = await runSpeech(
      samples: samples,
      synthesize: () => client.tts(input: phrase, instructions: '请清晰朗读'),
      transcribe: (audio) =>
          client.transcribe(audio: audio, language: AsrLanguage.zh),
      log: (line) => (line.startsWith('FAIL') ? stderr : stdout).writeln(line),
    );
    if (speechStatus != 0) exitCode = speechStatus;
  } finally {
    client.dispose();
  }
}

Future<void> check(String name, Future<bool> Function() request) async {
  try {
    if (await request()) {
      stdout.writeln('PASS $name');
      return;
    }
  } catch (_) {
    // Provider errors may include private request or response information.
  }
  stderr.writeln('FAIL $name');
  exitCode = 1;
}
