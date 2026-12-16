![A turquoise sound wave connects code brackets to speech bubbles on an indigo sky](.github/assets/mimo-community.svg)

# MiMo Community SDK for Dart and Flutter

**English** · [简体中文](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/README_ZH.md)

[![Version on pub.dev](https://img.shields.io/pub/v/mimo_flutter_sdk_community?label=pub.dev&color=087f8c)](https://pub.dev/packages/mimo_flutter_sdk_community)
[![CI status](https://github.com/nervouna/mimo_flutter_sdk_community/actions/workflows/architecture.yml/badge.svg?branch=main)](https://github.com/nervouna/mimo_flutter_sdk_community/actions/workflows/architecture.yml)
[![Supported Dart SDK](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fmimo_flutter_sdk_community&query=%24.latest.pubspec.environment.sdk&label=Dart&color=126aa0)](https://dart.dev/get-dart)
[![License](https://img.shields.io/github/license/nervouna/mimo_flutter_sdk_community?color=55516e)](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/LICENSE)

An **unofficial**, community-maintained Dart client for [Xiaomi MiMo](https://platform.xiaomimimo.com/). Stream chat replies, call tools, synthesize speech or transcribe audio. Use the Responses API or the OpenAI-compatible and Anthropic-compatible endpoints.

[Quick start](#quick-start) · [Upgrade to 1.0](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION.md) · [Models](#supported-models) · [API reference](https://pub.dev/documentation/mimo_flutter_sdk_community/latest/) · [Examples](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/example) · [Changelog](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CHANGELOG.md) · [Support](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SUPPORT.md)

## Installation

The SDK requires only Dart 3. Run this command in your backend Dart project root. For a new project, first run `dart create -t console mimo_demo` and then `cd mimo_demo`.

```sh
dart pub add mimo_flutter_sdk_community
```

Alternatively, add this dependency to your project’s `pubspec.yaml` and run `dart pub get`.

```yaml
dependencies:
  mimo_flutter_sdk_community: ^1.1.0
```

To try chat without a key, skip to the [offline Flutter demo](#flutter-integration).

## Quick start

Save this as `bin/hello.dart` on a trusted backend. Set `MIMO_API_KEY` in the server environment and run `dart run bin/hello.dart`. This makes one potentially billable request. **Keep the key on the server.** Route Flutter requests through your backend and never embed the key in a client build.

```dart
import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

Future<void> main() async {
  final key = Platform.environment['MIMO_API_KEY']?.trim();
  if (key == null || key.isEmpty) {
    stdout.writeln('SKIP: MIMO_API_KEY is missing.');
    return;
  }

  final client = MimoClient.withApiKey(key);
  try {
    stdout.writeln(await client.generateText(
      'Say hello in two words.',
      model: MimoModel.latest.id,
    ));
  } on MimoException catch (error) {
    stderr.writeln('MiMo request failed (HTTP ${error.statusCode ?? "unknown"}).');
    exitCode = 1;
  } catch (_) {
    stderr.writeln('Example failed. Check the input and response format.');
    exitCode = 1;
  } finally {
    client.dispose();
  }
}
```

`generateText` uses OpenAI chat with `mimo-v2.6-flash`. Pass `model: MimoModel.latestPro.id` or another nonblank string ID to override it. Both text helpers accept `system`, `temperature` and `maxCompletionTokens`. Blank prompts and model IDs fail locally.

## Stable API

Import `package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart` as above. All public exports follow semantic versioning, including advanced APIs such as `OpenAIService`, `AnthropicService`, `AnthropicSseData` and `JsonExtractor`. Breaking changes require a new major version. Direct `src/` imports are internal.

Minor releases may add enum values. Include a fallback in switches or revisit exhaustive switches on upgrade. Store model ID strings instead of enum indices. You can pass new IDs before they appear in `MimoModel`. The provider controls model availability, supported options and account access independently of SDK versions.

## Choose a task

From the repository root, run `dart pub get` first, then `dart example/chat.dart` or substitute a file below. Missing or blank keys skip cleanly. Each run with a key can cost one request unless noted. Use only inputs you can share with MiMo.

| Task | API | Example and optional arguments |
|---|---|---|
| One prompt | `generateText` | [mimo_flutter_sdk_community_example.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/mimo_flutter_sdk_community_example.dart) |
| History and usage | `chat` | [chat.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/chat.dart) |
| Live text or full reply | `streamText` / `collect()` | [streaming.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/streaming.dart) `--collect` |
| Two turns (two potentially billable requests) | `startChat` | [conversation.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/conversation.dart) `--cancel` |
| Describe a local PNG (path required) | `imageBase64` | [vision.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/vision.dart) `photo.png` |
| Convert JSON to a Dart object | `generateObject<T>` | [typed_object.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/typed_object.dart) |
| Run a local function and get an answer (up to two billable requests) | `generateText` | [local_tool.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/local_tool.dart) |
| Inspect tool calls | `chat` / `chatStream` | [tools.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/tools.dart) `--stream` |
| Reasoning | `OpenAIThinkingConfig` | [thinking.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/thinking.dart) |
| JSON object | `OpenAIResponseFormat` | [structured_output.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/structured_output.dart) |
| Anthropic blocks | `messages` / `messagesStream` | [anthropic.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/anthropic.dart) `--stream` / `--thinking` / `--tools` |
| Web search | `OpenAITool.webSearch()` | [search.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/search.dart) |
| WAV and optional recognition | `tts` / `transcribe` | [speech.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/speech.dart) `--save` / `--transcribe` |
| Responses events | `responses` / `responsesStream` | [responses.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/responses.dart) `--stream` |

Vision uploads only the PNG you specify. For a deliberately shared remote image, use `OpenAIMessageContent.imageUrl(url)`. Search enables provider-side web access. Speech keeps bytes in memory unless `--save` overwrites `output.wav`. Adding `--transcribe` sends the WAV for a second billable request.

## Features

| Feature | OpenAI endpoint | Anthropic endpoint |
|---------|:-:|:-:|
| Chat completion | ✅ | ✅ |
| Responses API | ✅ | — |
| Streaming (SSE) | ✅ | ✅ |
| Function calling | ✅ | ✅ |
| Web search | ✅ | — |
| Image understanding | ✅ | ✅ |
| Video understanding | ✅ | — |
| Audio understanding | ✅ | — |
| Text-to-speech (TTS) | ✅ | — |
| Speech recognition (ASR) | ✅ | — |
| Structured output | ✅ | — |
| Thinking mode | ✅ | ✅ |

## Supported models

`MimoModel.latest` is an alias for `MimoModel.latestFlash`. Each alias selects the recommended model for the installed SDK version without a network lookup. Check the changelog when upgrading because targets may change. To pin a model, pass a versioned ID such as `MimoModel.mimoV26Pro.id` or a specific model ID string.

| Versioned enum value | MimoModel alias | Model ID | Description |
|---|---|---|---|
| `MimoModel.mimoV26Pro` | `latestPro` | `mimo-v2.6-pro` | Reasoning |
| `MimoModel.mimoV26Flash` | `latestFlash` | `mimo-v2.6-flash` | Flash chat |
| `MimoModel.mimoV26ProUltraSpeed` | `latestProUltraSpeed` | `mimo-v2.6-pro-ultraspeed` | Pro UltraSpeed chat |
| `MimoModel.mimoV25Tts` | `latestTts` | `mimo-v2.5-tts` | Speech synthesis |
| `MimoModel.mimoV25Asr` | `latestAsr` | `mimo-v2.5-asr` | Speech recognition |

Upgrading from 0.2.0? Add `MimoModel.mimoV25Asr` to exhaustive switches. Existing TTS calls keep their defaults.

When migrating from 0.1.0, use V2.6 Pro for V2 Pro, V2.6 Flash for Omni or Flash, and V2.5 TTS for speech. The deprecated constants retain their original IDs and indices. Update exhaustive switches and any literal model IDs. Chat requests still accept strings. Feature availability depends on the model and account.

## Usage

### Responses API

Use `ResponsesRequest` with a string or a list of JSON input items. Add `instructions` to guide the model, `tools` and `toolChoice` for tool calls, or `text` to configure structured output. Include the conversation history in the input when needed. The SDK does not support `previous_response_id` or `background`.

`client.responses(request)` returns `result.outputText` joined from `output_text` blocks. Inspect `result.output` for function calls. With `client.responsesStream(request)`, forward `event.delta` for `response.output_text.delta` events. Keep `event.raw` private.

### Text and streaming

For live output, replace the quick start's `generateText` line with this loop.

```dart
await for (final part in client.streamText('Count from one to five.')) {
  stdout.write(part);
}
```

For an `OpenAIChatRequest` with history, read nullable `response.text` from `client.chat(request)` or iterate `client.chatStream(request).textDeltas()`. Both select choice index 0 and omit reasoning, tools and usage. With no plain text, `generateText` throws `MimoInvalidResponseException` and the text stream emits nothing. Use raw chunks for tools, or Anthropic Messages for typed content blocks.

### Collecting a streamed reply

If you manage history yourself, keep using `client.chatStream(request)`. It emits raw chunks and saves no turns. For a full reply, use `final reply = await client.chatStream(request).collect();` to consume all choices, tool calls, reasoning and trailing usage in one pass. Check each choice’s `finishReason` since collection can return token-limited output. For live text and a full reply, feed every chunk to `OpenAIChatAccumulator.add` in the same listener and call `finish()` once after normal completion.

### Saving and resuming a conversation

Run `dart example/conversation.dart` on a trusted backend. Both requests may be billed. Add `--cancel` to cancel the second turn after its first delta. Cancellation may still incur charges. To try just the first turn and restore, add `import 'dart:convert';` to the quick start and replace its `generateText` line with this code.

```dart
final chat = client.startChat(maxHistoryTurns: 2);
await chat.sendMessage('Name a planet with rings.');
final saved = jsonEncode(chat.exportHistory());
final resumed = client.startChat(maxHistoryTurns: 2)
  ..restoreHistory(jsonDecode(saved));
stdout.writeln(resumed.history.length);
```

Each session holds history in memory and resends retained messages on every turn, increasing token usage. `maxHistoryTurns` evicts the oldest user/assistant pairs. The default is unbounded. `history` is a read-only snapshot. Exports include private reasoning. Never log or display them. Encrypt persisted copies and isolate them by user. Reapply the system prompt and options when restoring. Invalid roles or text leave existing history intact. Use `clear()` while idle to forget the session’s turns.

`resumed.sendMessageStream(prompt)` emits only choice 0 text. Listen once. Render deltas as a provisional UI preview and refresh the transcript from `resumed.history` only after successful completion. Both send methods require nonblank assistant text at choice 0 and `finish_reason: stop`. Hitting the token limit (`length`) throws `MimoInvalidResponseException` and commits neither message, even after visible output.

For a Stop button, call `await subscription.cancel()` on the subscription returned by `listen` before completion, or use `break` in an `await for` loop. On cancellation or error, discard the preview. History stays unchanged. Finish or cancel before sending again, clearing, restoring or disposing the client.

### Convert JSON to a Dart object

Run `dart example/typed_object.dart`. The call to `client.generateObject<City>(prompt: ..., fromJson: City.fromJson)` enables JSON object mode. If choice 0 is refused, truncated or fails to parse as a single JSON object, the SDK throws `MimoInvalidResponseException` before conversion. The example checks for a nonblank string in `City.fromJson`. Converter errors propagate unchanged, so keep raw data out of exceptions. For manual decoding, see `chat` with `OpenAIResponseFormat.jsonObject()` in `structured_output.dart`.

### Let the model call a local function

Run `dart example/local_tool.dart` on a trusted backend. When the model requests `get_weather`, the callback accepts only a single field, `city`, with the value `Beijing`. It returns the fixed sample `{"celsius":21}` without network access. The SDK sends that result to the model and `generateText` returns the final text. The model can also answer directly.

- **Cost.** `maxSteps` counts model requests and defaults to 5. The example sets it to 2 for the initial request and final reply. Both may be billed. One request can produce multiple calls, with a limit of 32 callbacks per run. If no follow-up request remains or the batch exceeds the remaining callback budget, the SDK throws `MimoToolException` before running that batch.
- **Execution.** Only functions you explicitly register as `MimoTool` instances for this run can execute. Before running callbacks in order, the SDK checks the entire batch structurally for function calls, unique IDs, registered names and JSON object arguments. Your application must enforce the full JSON schema, user permissions and timeouts. Callback or result encoding failures raise `MimoToolException` and stop later calls. Side effects cannot be rolled back, including those of a failing callback.
- **Privacy.** Return only text or JSON-encodable values you can share with MiMo. The SDK sends the assistant’s `tool_calls` back with any accompanying `reasoning_content`, followed by tool results matched by call ID. Preserve these fields when managing history manually. Never log reasoning, arguments, results or raw exceptions. The typed object and local tool examples use `runExample` to skip missing or blank keys, report sanitized failures and dispose the client in `finally`.

### Inspect tool arguments manually

Run `dart example/tools.dart` to inspect calls or add `--stream` to assemble argument fragments. Neither mode executes functions.

Use `call.function.parseArguments()` on a complete call. It accepts `{}` and throws `FormatException` for invalid JSON or a non-object. The legacy `parsedArguments` returns an empty map on failure. Validate the tool name, schema and user permissions before executing anything.

The legacy `toolCalls` view includes only entries with all fields in the current event. Their arguments can still be JSON fragments. Keep one `OpenAIToolCallAccumulator` per choice and pass each entry in `choice.delta.toolCallDeltas` to `add` in arrival order. It groups fragments by tool index and throws `StateError` on conflicting metadata.

Call `finish()` after the choice ends normally. It throws `StateError` for missing fields. Even when all fields are present, use `parseArguments()` to validate the JSON. Never execute an incomplete call.

### Text-to-speech (TTS)

The default model is `mimo-v2.5-tts`. The client submits the text as an assistant message to chat completions and decodes `choices[0].message.audio.data`. Write the returned bytes directly. Replace the quick start’s `generateText` line with this example to write WAV output using the default voice (`mimo_default`). This overwrites `output.wav`.

```dart
final audioBytes = await client.tts(
  input: 'Hello, this is MiMo TTS.',
  instructions: 'Speak slowly and clearly.',
  voiceId: 'mimo_default',
  format: TtsAudioFormat.wav,
);

await File('output.wav').writeAsBytes(audioBytes);
```

Use `instructions` to describe how to speak. A preset `voiceId` overrides the `voice` enum. Both parameters are optional. Omit them instead of passing blank strings.

### Speech recognition (ASR)

Pass the WAV bytes from the previous example directly to `transcribe()`. The SDK encodes the audio for `mimo-v2.5-asr` and returns the transcript as a string.

```dart
final transcript = await client.transcribe(
  audio: audioBytes,
  format: AsrAudioFormat.wav,
  language: AsrLanguage.en,
);
stdout.writeln(transcript.length);
```

Use `AsrAudioFormat.wav` (default) or `AsrAudioFormat.mp3` to match your file. The Base64-encoded audio must fit within 10 MiB. You can omit `language` or select `AsrLanguage.auto`, `AsrLanguage.zh` or `AsrLanguage.en`.

A nonblank `modelId` overrides the `model` enum for TTS. Run `dart example/speech.dart --transcribe` to try both calls. Only upload authorized recordings and keep transcripts out of logs.

### Flutter integration

Try the [offline walkthrough](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo) without a MiMo account. The [Flutter web app](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo/flutter_chat) talks only to the [local Dart backend](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo/backend) at `http://127.0.0.1:8787`. Only the backend calls MiMo.

For this demo, use Chrome and stable Flutter with web support. Flutter includes Dart. Clone with `git clone https://github.com/nervouna/mimo_flutter_sdk_community.git` and open two terminals in the cloned repository root.

**Terminal 1** — Leave the backend running.

```sh
cd demo/backend
dart pub get
dart run bin/server.dart
```

**Terminal 2** — Start the UI.

```sh
cd demo/flutter_chat
flutter pub get
flutter run -d web-server --release --web-hostname=127.0.0.1 --web-port=7357 --no-web-resources-cdn
```

Open `http://127.0.0.1:7357` in Chrome. **Offline demo** is the default. Send a prompt with an optional PNG or JPEG (one, up to 1 MiB) for a streamed sample reply. Record up to 60 seconds or upload WAV or MP3 (up to 5 MiB) for a sample transcript. Play a reply to hear a WAV chime.

The UI keeps up to ten completed exchanges in memory and resends their text. The backend saves no history. Reload or choose **New conversation** before switching modes. For live use, set `MIMO_API_KEY` only in the backend environment, restart terminal 1’s server with `dart run bin/server.dart --live` and refresh the status badge. Text, history, images and audio can reach MiMo. Requests including retries and speech may cost money.

Keep the demo on loopback. Other local programs can access it. Production backends need HTTPS, authentication, authorization, quotas, input validation, timeouts and private key storage. Cancel upstream subscriptions on disconnect and dispose of the SDK client at shutdown.

### Test locally

Add `http` as a dev dependency with `dart pub add dev:http`. This standalone backend example uses a fixed reply and needs no real key or network.

```dart
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

Future<void> main() async {
  final client = MimoClient(
    config: const MimoClientConfig(apiKey: 'offline'),
    httpClient: MockClient((_) async => http.Response(
      '{"id":"test","object":"chat.completion","created":0,"model":"mock",'
      '"choices":[{"index":0,"message":{"role":"assistant","content":"Hi"}}]}',
      200,
    )),
  );
  try {
    final reply = await client.generateText('Hello');
    if (reply != 'Hi') throw StateError('Unexpected reply');
  } finally {
    client.dispose();
  }
}
```

## Configuration

For custom `baseUrl`, `headers` or timeouts, pass `MimoClientConfig` to `MimoClient(config: config)`. Inject HTTP clients via `MimoClient(config: config, httpClient: transport)`. Disposal closes the transport by default. Choose `chatStream` or `messagesStream` for streaming and `chat` or `messages` for a single result. The method controls the wire mode.

### Upgrading from 0.4.0 or 0.8.0

1.0.0 removes `OpenAIChatRequest.stream`, `AnthropicMessagesRequest.stream` and `MimoClientConfig.httpClient`. Delete the flags and move any HTTP client to `MimoClient`. For a shared transport set `closeHttpClient: false` and let its owner close it. See the [migration guide](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION.md) for before and after examples, manual JSON and changes to error handling since 0.4.0.

### Upgrading from 0.3.0

Existing chat calls can stay as they are. Review these settings for long-running requests.

- `connectTimeout` covers sending the request through receipt of response headers. `receiveTimeout` limits inactivity between body chunks, including SSE and error bodies. Both raise `MimoNetworkException` on timeout.
- Cancel the SSE subscription or break out of `await for` to stop reading the source stream.
- `maxRetries` defaults to zero. If enabled, retries apply only to HTTP 429, 502, 503 and 504 before any output reaches you. Network failures and partial streams are never replayed automatically. A repeated request may be billed again.

Eligible retries honor `Retry-After` seconds or HTTP dates up to 60 seconds. Longer waits surface the error with `retryAfter`. Missing or invalid hints use exponential backoff from 100 ms to 1600 ms. `isRetryable` describes HTTP status eligibility alone.

## Diagnostics and troubleshooting

Set `MimoClientConfig.onDiagnostic` to observe attempt, status, retry and timeout events. Record `kind`, fixed `route`, one-based `attempt` and applicable `statusCode`, `phase` or `delay`. Avoid logging exceptions, headers, payloads, audio and transcripts. `MimoException` can carry nullable `requestId` and `errorCode` for private support. Redacted errors may omit details.

- **401** (`MimoAuthenticationException`) Check the backend key. For **400/403** (`MimoApiException`), check the request and model access.
- **429** (`MimoRateLimitException`) Reduce concurrency and respect `retryAfter`. For **5xx** (`MimoServerException`), check service availability before retrying.
- **Timeout** Check `MimoNetworkException.phase` for `headers` or `body` before adjusting the corresponding timeout.
- **Missing text** Inspect the choice for a tool call. Treat `MimoInvalidResponseException` as an unusable result and avoid replaying partial output.

## Optional live checks

From the repository root, inject `MIMO_API_KEY` into the environment and set `MIMO_BASE_URL` to a trusted HTTPS origin only. Omit paths such as `/v1`, credentials, queries and fragments. Without either variable the check skips. Running it makes real OpenAI-compatible, Anthropic-compatible, Responses (both modes) and speech requests that can incur charges. The speech check synthesizes a short WAV and transcribes the same bytes.

```sh
MIMO_BASE_URL=https://api.xiaomimimo.com dart tool/live_check.dart
```

## Requirements

- Dart SDK >= 3.0.0 and < 4.0.0
- A Xiaomi MiMo API key from [platform.xiaomimimo.com](https://platform.xiaomimimo.com/) for live requests only

CI runs the tests on Dart 3.0.0 and stable. The stable job also checks static analysis and import boundaries, then uploads LCOV coverage for `lib/` as a GitHub Actions artifact.

## Community

- [Get help](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SUPPORT.md) · [Report a bug](https://github.com/nervouna/mimo_flutter_sdk_community/issues/new?template=bug_report.yml) · [Request a feature](https://github.com/nervouna/mimo_flutter_sdk_community/issues/new?template=feature_request.yml)
- [Contributing](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CONTRIBUTING.md) · [Code of conduct](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CODE_OF_CONDUCT.md)
- [Security policy](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SECURITY.md) · [Report a vulnerability privately](https://github.com/nervouna/mimo_flutter_sdk_community/security/advisories/new)

Remove keys, private payloads, recordings and transcripts before sharing a public report.

## License

[WTFPL](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/LICENSE)
