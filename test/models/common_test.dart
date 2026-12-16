import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

void main() {
  group('MimoApiFormat', () {
    test('values contains openai and anthropic', () {
      expect(MimoApiFormat.values, hasLength(2));
      expect(MimoApiFormat.openai.name, 'openai');
      expect(MimoApiFormat.anthropic.name, 'anthropic');
    });
  });

  group('MimoModel', () {
    test('preserves legacy names and IDs at their original indices', () {
      final legacy = MimoModel.values.take(4);
      expect(legacy.map((model) => model.name), [
        'mimoV2Pro',
        'mimoV2Omni',
        'mimoV2Flash',
        'mimoV2Tts',
      ]);
      expect(legacy.map((model) => model.id), [
        'mimo-v2-pro',
        'mimo-v2-omni',
        'mimo-v2-flash',
        'mimo-v2-tts',
      ]);
    });

    test('maps V2.6 chat and V2.5 speech models in order', () {
      expect(MimoModel.values.skip(4).take(5), [
        MimoModel.mimoV26Pro,
        MimoModel.mimoV26Flash,
        MimoModel.mimoV25Tts,
        MimoModel.mimoV26ProUltraSpeed,
        MimoModel.mimoV25Asr,
      ]);
      expect(MimoModel.mimoV26Pro.id, 'mimo-v2.6-pro');
      expect(MimoModel.mimoV26Flash.id, 'mimo-v2.6-flash');
      expect(MimoModel.mimoV25Tts.id, 'mimo-v2.5-tts');
      expect(MimoModel.mimoV26ProUltraSpeed.id, 'mimo-v2.6-pro-ultraspeed');
      expect(MimoModel.mimoV25Asr.id, 'mimo-v2.5-asr');
    });

    test('latest aliases are constants for existing enum values', () {
      const aliases = [
        MimoModel.latest,
        MimoModel.latestFlash,
        MimoModel.latestPro,
        MimoModel.latestProUltraSpeed,
        MimoModel.latestTts,
        MimoModel.latestAsr,
      ];
      expect(aliases, [
        MimoModel.mimoV26Flash,
        MimoModel.mimoV26Flash,
        MimoModel.mimoV26Pro,
        MimoModel.mimoV26ProUltraSpeed,
        MimoModel.mimoV25Tts,
        MimoModel.mimoV25Asr,
      ]);
      expect(MimoModel.values, hasLength(9));
    });

    test('model IDs are unique', () {
      final ids = MimoModel.values.map((model) => model.id);
      expect(ids.toSet(), hasLength(MimoModel.values.length));
    });
  });

  group('ThinkingMode', () {
    test('enabled has value "enabled"', () {
      expect(ThinkingMode.enabled.value, 'enabled');
    });
    test('disabled has value "disabled"', () {
      expect(ThinkingMode.disabled.value, 'disabled');
    });
  });

  group('TtsVoice', () {
    test('each voice has correct value', () {
      expect(TtsVoice.mimoDefault.value, 'mimo_default');
      expect(TtsVoice.defaultZh.value, 'default_zh');
      expect(TtsVoice.defaultEn.value, 'default_en');
    });
  });

  group('TtsAudioFormat', () {
    test('wav has value "wav"', () {
      expect(TtsAudioFormat.wav.value, 'wav');
    });
    test('pcm16 has value "pcm16"', () {
      expect(TtsAudioFormat.pcm16.value, 'pcm16');
    });
  });

  group('FinishReason', () {
    test('each reason has correct value', () {
      expect(FinishReason.stop.value, 'stop');
      expect(FinishReason.length.value, 'length');
      expect(FinishReason.toolCalls.value, 'tool_calls');
      expect(FinishReason.contentFilter.value, 'content_filter');
      expect(FinishReason.endTurn.value, 'end_turn');
      expect(FinishReason.maxTokens.value, 'max_tokens');
    });

    test('fromString returns correct reason for known values', () {
      expect(FinishReason.fromString('stop'), FinishReason.stop);
      expect(FinishReason.fromString('length'), FinishReason.length);
      expect(FinishReason.fromString('tool_calls'), FinishReason.toolCalls);
      expect(FinishReason.fromString('content_filter'), FinishReason.contentFilter);
      expect(FinishReason.fromString('end_turn'), FinishReason.endTurn);
      expect(FinishReason.fromString('max_tokens'), FinishReason.maxTokens);
    });

    test('fromString returns null for unknown value', () {
      expect(FinishReason.fromString('bogus'), isNull);
    });

    test('fromString returns null for null input', () {
      expect(FinishReason.fromString(null), isNull);
    });
  });
}
