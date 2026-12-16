import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

/// Add --transcribe for a second billable request using the generated WAV.
Future<void> main([List<String> args = const []]) => runExample((client) async {
      final bytes = await client.tts(
        model: MimoModel.latestTts,
        input: '你好，世界。',
        instructions: '请用普通话清晰地朗读。',
        voiceId: 'mimo_default',
        format: TtsAudioFormat.wav,
      );
      stdout.writeln('Generated ${bytes.length} WAV bytes.');
      if (args.contains('--save')) {
        await File('output.wav').writeAsBytes(bytes);
      }
      if (args.contains('--transcribe')) {
        final transcript = await client.transcribe(
          audio: bytes,
          format: AsrAudioFormat.wav,
          language: AsrLanguage.zh,
        );
        stdout.writeln('Transcript length: ${transcript.length}');
      }
    });
