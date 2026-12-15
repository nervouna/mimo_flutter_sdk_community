import 'dart:async';
import 'dart:math';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

const phrase = '你好世界';

/// Null selects the normal single round trip.
int? parseSamples(List<String> args) {
  if (args.isEmpty) return null;
  if (args.length == 1 && args.single == '--asr-diagnostics') return 4;
  if (args.length == 2 && args.contains('--asr-diagnostics')) {
    final option =
        args.firstWhere((arg) => arg != '--asr-diagnostics', orElse: () => '');
    final match = RegExp(r'^--samples=([1-9]|10)$').firstMatch(option);
    if (match != null) return int.parse(match.group(1)!);
  }
  throw const FormatException('Invalid diagnostic options.');
}

String _category(Object error) {
  if (error is TimeoutException) return 'timeout';
  if (error is MimoNetworkException) {
    return error.message == 'Request timed out.' ? 'timeout' : 'network';
  }
  if (error is MimoException) {
    return error.statusCode == null
        ? 'malformed-reply'
        : 'http-${error.statusCode}';
  }
  if (error is FormatException) return 'malformed-reply';
  return 'unexpected';
}

// Indices and lengths count Unicode code points, not UTF-16 code units.
String _comparison(String text) {
  if (text == phrase) return '';
  final expected = phrase.runes.toList();
  final actual = text.runes.toList();
  var index = 0;
  while (index < min(expected.length, actual.length) &&
      expected[index] == actual[index]) {
    index++;
  }
  final reason = actual.isEmpty ? 'empty-transcript' : 'mismatch';
  return '$reason expected_length=${expected.length} '
      'actual_length=${actual.length} first_difference=$index';
}

/// Returns a process exit code. Only fixed labels and numeric metadata are logged.
Future<int> runSpeech({
  required Future<List<int>> Function() synthesize,
  required Future<String> Function(List<int>) transcribe,
  required void Function(String) log,
  int? samples,
}) async {
  var status = 0;
  final diagnostics = samples != null;
  final punctuation = RegExp(r'[\s\p{P}]', unicode: true);
  for (var sample = 1; sample <= (samples ?? 1); sample++) {
    final timer = Stopwatch()..start();
    var bytes = 0;
    final label = diagnostics ? ' sample=$sample' : '';
    void report(String stage, String reason, {int? attempt}) {
      final result = reason.isEmpty ? 'PASS' : 'FAIL';
      if (reason.isNotEmpty) status = 1;
      final detail = diagnostics
          ? '$label attempt=${attempt ?? 1} bytes=$bytes elapsed_ms=${timer.elapsedMilliseconds}'
          : '';
      log('$result $stage$detail${reason.isEmpty ? '' : ' $reason'}');
    }

    final List<int> audio;
    try {
      audio = await synthesize();
      bytes = audio.length;
    } catch (error) {
      report('TTS', _category(error));
      log('SKIP ASR$label tts-failed');
      continue;
    }
    if (bytes <= 44 ||
        String.fromCharCodes(audio, 0, 4) != 'RIFF' ||
        String.fromCharCodes(audio, 8, 12) != 'WAVE') {
      report('TTS', 'invalid-wav');
      log('SKIP ASR$label invalid-wav');
      continue;
    }
    report('TTS', '');
    String? first;
    for (var attempt = 1; attempt <= (diagnostics ? 2 : 1); attempt++) {
      timer.reset();
      try {
        final text = (await transcribe(audio)).replaceAll(punctuation, '');
        report('ASR', _comparison(text), attempt: attempt);
        if (attempt == 1) {
          first = text;
        } else if (first != null) {
          log('ASR$label differ=${first != text}');
        }
      } catch (error) {
        report('ASR', _category(error), attempt: attempt);
      }
    }
  }
  return status;
}
