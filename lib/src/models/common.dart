/// API format selector.
enum MimoApiFormat {
  openai,
  anthropic,
}

/// Supported model identifiers.
///
/// The `latest` aliases are fixed for each SDK release and may change on
/// upgrade. Use a versioned value to pin a model ID.
enum MimoModel {
  @Deprecated('Use MimoModel.mimoV26Pro instead.')
  mimoV2Pro('mimo-v2-pro'),
  @Deprecated('Use MimoModel.mimoV26Flash instead.')
  mimoV2Omni('mimo-v2-omni'),
  @Deprecated('Use MimoModel.mimoV26Flash instead.')
  mimoV2Flash('mimo-v2-flash'),
  @Deprecated('Use MimoModel.mimoV25Tts instead.')
  mimoV2Tts('mimo-v2-tts'),

  mimoV26Pro('mimo-v2.6-pro'),
  mimoV26Flash('mimo-v2.6-flash'),
  mimoV25Tts('mimo-v2.5-tts'),
  mimoV26ProUltraSpeed('mimo-v2.6-pro-ultraspeed'),
  mimoV25Asr('mimo-v2.5-asr');

  const MimoModel(this.id);
  final String id;

  /// The recommended general-purpose model, currently [latestFlash].
  static const latest = latestFlash;

  /// The recommended Flash model for this SDK release.
  static const latestFlash = mimoV26Flash;

  /// The recommended Pro model for this SDK release.
  static const latestPro = mimoV26Pro;

  /// The recommended Pro UltraSpeed model for this SDK release.
  static const latestProUltraSpeed = mimoV26ProUltraSpeed;

  /// The recommended speech synthesis model for this SDK release.
  static const latestTts = mimoV25Tts;

  /// The recommended speech recognition model for this SDK release.
  static const latestAsr = mimoV25Asr;
}

/// Thinking mode configuration.
enum ThinkingMode {
  enabled('enabled'),
  disabled('disabled');

  const ThinkingMode(this.value);
  final String value;
}

/// TTS voice options.
enum TtsVoice {
  mimoDefault('mimo_default'),
  defaultZh('default_zh'),
  defaultEn('default_en');

  const TtsVoice(this.value);
  final String value;
}

/// TTS audio format.
enum TtsAudioFormat {
  wav('wav'),
  pcm16('pcm16');

  const TtsAudioFormat(this.value);
  final String value;
}

/// Finish reason for chat completions.
enum FinishReason {
  stop('stop'),
  length('length'),
  toolCalls('tool_calls'),
  contentFilter('content_filter'),
  endTurn('end_turn'),
  maxTokens('max_tokens');

  const FinishReason(this.value);
  final String value;

  static FinishReason? fromString(String? value) {
    if (value == null) return null;
    for (final reason in FinishReason.values) {
      if (reason.value == value) return reason;
    }
    return null;
  }
}

/// Encoded audio accepted by speech recognition.
enum AsrAudioFormat {
  wav('audio/wav'),
  mp3('audio/mpeg');

  const AsrAudioFormat(this.mimeType);
  final String mimeType;
}

/// Optional language hint for speech recognition.
enum AsrLanguage { auto, zh, en }
