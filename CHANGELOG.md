# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.4.0] - 2026-12-15

### Added

- Use `responses()` or `responsesStream()` for text, input items and tools.
  See `example/responses.dart` for both modes.
- Opt in to retries for HTTP 429, 502, 503 and 504 with `maxRetries`.
  The default is zero. Repeated requests may incur additional charges.
- CI now tests Dart 3.0.0 and stable, and uploads LCOV coverage on stable.

### Changed

- Review timeout settings when upgrading. `connectTimeout` now applies through
  response headers and `receiveTimeout` limits inactivity in the body, including SSE.
  Timeouts surface as `MimoNetworkException`.
- Cancelling an SSE subscription now cancels the underlying stream.

## [0.3.0] - 2026-12-15

### Added

- Transcribe WAV or MP3 bytes with `MimoClient.transcribe()` and MiMo V2.5 ASR.
  Choose automatic language detection, Chinese or English.
- Pass optional speaking instructions and a preset voice ID to `tts()`.
- Try a speech synthesis and transcription round trip in `example/speech.dart`
  and the opt-in live checks.

### Migration

- Existing TTS calls keep their defaults. Include `MimoModel.mimoV25Asr`
  in exhaustive switches over `MimoModel`.

## [0.2.0] - 2026-12-15

### Added

- Select MiMo V2.6 Pro, Flash, Pro UltraSpeed and V2.5 TTS via `MimoModel`.
- Run optional OpenAI, Anthropic and speech checks with `dart tool/live_check.dart`.

### Changed

- `MimoClient.tts()` now defaults to `mimo-v2.5-tts`, sends assistant text to
  `/v1/chat/completions` and decodes the nested Base64 audio into bytes.
- OpenAI requests use OpenAI headers even when the configured default is Anthropic.

### Deprecated

- The four V2 model constants retain their original IDs and indices.
  Migrate exhaustive switches to cover the four new values.

## [0.1.0] - 2026-03-27

### Added

- OpenAI-compatible chat completion with `MimoClient.chat()`
- Anthropic-compatible messages with `MimoClient.messages()`
- SSE streaming for both OpenAI and Anthropic endpoints
- Tool use / function calling support
- Multimodal input (image + text)
- Text-to-speech (TTS) generation
- Thinking mode (chain-of-thought) for both endpoints
- Web search tool integration
- Structured output with JSON mode
- Configurable base URL, API key, and timeout
- Custom HTTP client injection
- Comprehensive error hierarchy with `MimoException`
