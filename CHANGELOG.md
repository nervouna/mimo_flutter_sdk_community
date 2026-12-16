# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.1.0] - 2026-12-16

### Added

- Added `MimoModel.latest` (Flash), `latestFlash`, `latestPro`, `latestProUltraSpeed`, `latestTts` and `latestAsr` as constant aliases. Their targets may change when you upgrade the SDK. Existing enum values, model IDs and client defaults are unchanged.

## [1.0.0] - 2026-12-15

### Stable API

- The public exports of `package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart`
  now follow semantic versioning, including the advanced services. The SDK
  remains pure Dart 3. The Flutter demo and its backend stay separate.
- See the [upgrade guide](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION.md)
  ([简体中文](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION_ZH.md))
  for changes since 0.4.0 and the shorter path from 0.8.0.

### Breaking changes

- Removed `OpenAIChatRequest.stream` and `AnthropicMessagesRequest.stream`.
  Choose `chatStream` or `messagesStream` for streaming. Direct `toJson()`
  calls on these requests now always start with `stream: false`.
- Removed `MimoClientConfig.httpClient`. Pass `httpClient` to `MimoClient`.
  Disposal still closes injected clients by default. Set `closeHttpClient: false`
  when borrowing a shared client.

## [0.8.0] - 2026-12-15

### Added

- Try streaming chat, images, transcription and speech playback in the
  [Flutter web demo](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo).
  Its local Dart backend runs offline by default without a MiMo account.
  Live requests are opt-in and may incur charges.
- A separate demo workflow tests both packages, exercises the Flutter gateway
  against the offline backend and builds the release web app. The published
  SDK remains Dart-only with no API changes.

## [0.7.0] - 2026-12-15

### Added

- Convert a JSON object to a Dart type with `generateObject<T>` and a
  `fromJson` converter. See `example/typed_object.dart`.
- Pass registered `MimoTool` callbacks to `generateText` to send local results
  back to the model for a final answer. See `example/local_tool.dart`.
  Each model request counts toward `maxSteps` and may incur charges.
  Validate arguments in your callbacks. Side effects cannot be rolled back.

## [0.6.0] - 2026-12-15

### Added

- Collect a chat stream into an `OpenAIChatResponse` with `collect()`, including
  tool calls, reasoning, single-choice audio and trailing usage. Use
  `OpenAIChatAccumulator` to process live deltas in the same pass.
- Use `client.startChat(maxHistoryTurns: 2)` for bounded text conversations.
  Send with `sendMessage` or `sendMessageStream` and resume with
  `exportHistory` and `restoreHistory`. Protect exports containing reasoning.
  Cancelled, failed and token-limited turns leave history unchanged.

### Migration

- Update the dependency to `^0.6.0` and run `dart pub get`. Keep `chatStream`
  for raw chunks and manual history. When switching to a session, send only
  the new prompt and treat streamed text as provisional until success.

## [0.5.0] - 2026-12-15

### Added

- Start with `MimoClient.withApiKey` and use `generateText` or `streamText`
  for plain text from choice 0. Both default to `mimo-v2.6-flash`. For chat
  with history, use `OpenAIChatResponse.text` or `chatStream(request).textDeltas()`.
- Pass a nonblank string `modelId` to `tts()` to override the model enum.
- Observe attempts, HTTP status, retries and timeouts without payloads via
  `MimoClientConfig.onDiagnostic`. Inspect `MimoNetworkException.phase` for
  timeouts and `MimoException` for `requestId`, `errorCode`, `retryAfter`
  and `isRetryable`.
- Both guides now include a backend quick start and separate examples by
  task so you can choose which requests to run.

### Fixed

- Opt-in retries honor `Retry-After` seconds and HTTP dates up to 60 seconds.
  Longer waits surface the error immediately. Retries remain off by default.
- Chat, Messages and Responses now report malformed JSON and SSE replies as
  `MimoInvalidResponseException` and provider errors in successful responses
  as `MimoApiException`. Update handlers that relied on raw decoding errors.
  Speech errors redact sensitive data.
- OpenAI streams preserve partial tool calls in `OpenAIDelta.toolCallDeltas`.
  The legacy `toolCalls` view skips entries with missing fields and can still
  contain truncated JSON. Use one `OpenAIToolCallAccumulator` per choice,
  add fragments in order and call `finish()` after the choice ends. Then use
  `parseArguments()` to reject invalid or non-object JSON. The legacy
  `parsedArguments` still returns an empty map on failure.

### Migration

- Move deprecated `MimoClientConfig.httpClient` to the `MimoClient` constructor.
  Disposal still closes injected clients by default. Set `closeHttpClient: false`
  to borrow a shared transport and let its owner close it.
- Replace deprecated `OpenAIChatRequest.stream` and `AnthropicMessagesRequest.stream`
  with method selection (`chat`/`chatStream`, `messages`/`messagesStream`).
  Both request types still serialize `stream` as `false` by default.
  Removal of both flags and config-based injection is planned for 1.0.0.
- Dart 3.0.0 remains the minimum supported SDK.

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
