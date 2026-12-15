import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

/// Backend example. With a key, this makes two potentially billable requests.
Future<void> main() async {
  final key = Platform.environment['MIMO_API_KEY']?.trim();
  if (key == null || key.isEmpty) {
    stdout.writeln('SKIP: MIMO_API_KEY is missing.');
    return;
  }

  final client = MimoClient(config: MimoClientConfig(apiKey: key));
  try {
    final bytes = await client.tts(
      input: '你好，世界。',
      instructions: '请用普通话清晰地朗读。',
      voiceId: 'mimo_default',
      format: TtsAudioFormat.wav,
    );
    final transcript = await client.transcribe(
      audio: bytes,
      format: AsrAudioFormat.wav,
      language: AsrLanguage.zh,
    );
    stdout.writeln(transcript);
  } catch (_) {
    stderr.writeln('Speech request failed.');
    exitCode = 1;
  } finally {
    client.dispose();
  }
}
