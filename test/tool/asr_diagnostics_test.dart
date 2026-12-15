import 'dart:async';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

import '../../tool/asr_diagnostics.dart';

List<int> wav() => [...'RIFF....WAVE'.codeUnits, ...List.filled(40, 0)];

void main() {
  late List<String> lines;
  setUp(() => lines = []);

  Future<int> run(Future<String> Function(List<int>) transcribe,
      {Future<List<int>> Function()? synthesize, int? samples}) {
    return runSpeech(
      synthesize: synthesize ?? () async => wav(),
      transcribe: transcribe,
      log: lines.add,
      samples: samples,
    );
  }

  test('diagnostics is explicit and bounded', () {
    expect(parseSamples([]), isNull);
    expect(parseSamples(['--asr-diagnostics']), 4);
    expect(parseSamples(['--asr-diagnostics', '--samples=10']), 10);
    for (final args in [
      ['--samples=1'],
      ['--asr-diagnostics', '--samples=0'],
      ['--asr-diagnostics', '--samples=11'],
      ['--asr-diagnostics', '--samples=no'],
    ]) {
      expect(() => parseSamples(args), throwsFormatException);
    }
  });

  test('default run ignores whitespace and punctuation only', () async {
    expect(await run((_) async => ' 你好， 世界！'), 0);
    expect(lines, ['PASS TTS', 'PASS ASR']);
    expect(await run((_) async => '你好世届'), 1);
    expect(lines.last, contains('mismatch'));
    expect(lines.last, isNot(contains('世届')));
    expect(await run((_) async => '！ '), 1);
    expect(lines.last, contains('empty-transcript'));
  });

  test('repeats same sample twice, then synthesizes fresh audio', () async {
    final samples = <List<int>>[];
    var calls = 0;
    final result = await run((bytes) async {
      expect(bytes, same(samples[calls ~/ 2]));
      calls++;
      return calls == 1 ? '你好世届' : '你好世界';
    }, synthesize: () async {
      expect(calls, samples.length * 2);
      samples.add(wav());
      return samples.last;
    }, samples: 4);
    expect(result, 1);
    expect(calls, 8);
    final report = lines.join('\n');
    for (final expected in [
      'sample=4',
      'attempt=2',
      'bytes=52',
      'elapsed_ms=',
      'expected_length=4',
      'actual_length=4',
      'first_difference=3',
      'differ=true',
      'differ=false',
    ]) {
      expect(report, contains(expected));
    }
    expect(report, isNot(contains('你好')));
  });

  test('failed TTS and invalid WAV skip ASR', () async {
    var calls = 0;
    for (final synthesize in <Future<List<int>> Function()>[
      () async => throw const MimoNetworkException('private'),
      () async => [1, 2, 3],
    ]) {
      expect(
          await run((_) async {
            calls++;
            return '你好世界';
          }, synthesize: synthesize),
          1);
    }
    expect(calls, 0);
    expect(lines.where((s) => s.startsWith('SKIP ASR')), hasLength(2));
    expect(lines.join(), contains('invalid-wav'));
    expect(lines.join(), isNot(contains('FAIL ASR')));
    expect(lines.join(), isNot(contains('private')));
  });

  test('classifies without leaking provider details', () async {
    for (final entry in <Object, String>{
      TimeoutException('private'): 'timeout',
      const MimoNetworkException('private'): 'network',
      const MimoAuthenticationException('private'): 'http-401',
      const MimoException('private'): 'malformed-reply',
      Exception('private'): 'unexpected',
    }.entries) {
      expect(await run((_) async => throw entry.key), 1);
      expect(lines.last, contains(entry.value));
      expect(lines.last, isNot(contains('private')));
    }
  });
}
