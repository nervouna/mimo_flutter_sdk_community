# Upgrade to MiMo Community SDK 1.0.0

**English** · [简体中文](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION_ZH.md) · [Quick start](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/README.md#quick-start)

Set `mimo_flutter_sdk_community: ^1.0.0` under `dependencies`, run `dart pub get`, then run `dart analyze` and your tests. Dart 3.0 remains the minimum.

- **From 0.8.0** — Check the three removals below. If you already select streaming by method and inject the HTTP client directly, keep those calls. The two demo packages remain independent of the published SDK.
- **From 0.4.0** — Make the same edits and review [error handling and new helpers](#changes-since-040). The removed options were accepted in 0.4.0 and deprecated in 0.5.0 through 0.8.0.

## Choose streaming by method

Remove the `stream` constructor argument and field reads on both `OpenAIChatRequest` and `AnthropicMessagesRequest`. If you used `request.stream` to choose a method, keep that choice in your application. The SDK method already controlled the outgoing flag in 0.4.0.

**Before (0.4–0.8)** — These excerpts use a configured `MimoClient client` and a string `model`.

```dart
final chat = OpenAIChatRequest(
  model: model,
  messages: [OpenAIMessage.user('Hi')],
  stream: true,
);
final messages = AnthropicMessagesRequest(
  model: model,
  maxTokens: 128,
  messages: [AnthropicMessage.user('Hi')],
  stream: true,
);
final chunks = client.chatStream(chat);
final events = client.messagesStream(messages);
```

**After (1.0)** — Listen once to each stream you need. For a single reply use `await client.chat(chat)` or `await client.messages(messages)` instead.

```dart
final chat = OpenAIChatRequest(
  model: model,
  messages: [OpenAIMessage.user('Hi')],
);
final messages = AnthropicMessagesRequest(
  model: model,
  maxTokens: 128,
  messages: [AnthropicMessage.user('Hi')],
);
final chunks = client.chatStream(chat);
final events = client.messagesStream(messages);
```

Previously, direct `toJson()` calls preserved the supplied flag (default `false`). Both requests now return a fresh map with `stream: false` every time. Only when building your own streaming HTTP body, set the flag on that map. The same edit works for `messages.toJson()`.

```dart
final body = chat.toJson()..['stream'] = true;
```

`ResponsesRequest.toJson()` still omits `stream`. The `responses` and `responsesStream` methods set it when sending.

## Choose who closes the HTTP client

**Before (0.4–0.8)** — `MimoClientConfig.httpClient` supplied a fallback when no client was passed directly. Here `transport` is an `http.Client`, `key` is a server-side string and `chat` is the request above.

```dart
final client = MimoClient(
  config: MimoClientConfig(apiKey: key, httpClient: transport),
);
try {
  await client.chat(chat);
} finally {
  client.dispose();
}
```

**After (1.0), dedicated transport** — Remove `httpClient` from `MimoClientConfig` and any reads of `config.httpClient`. Pass the transport directly. If you used both parameters, retain the direct one. As before, `dispose()` closes the injected client once by default.

```dart
final client = MimoClient(
  config: MimoClientConfig(apiKey: key),
  httpClient: transport,
);
try {
  await client.chat(chat);
} finally {
  client.dispose();
}
```

**After (1.0), shared transport** — Use `closeHttpClient: false` (available since 0.5.0). Run `dart pub add http` if your backend imports `package:http` directly.

```dart
import 'package:http/http.dart' as http;
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

Future<String> ask(http.Client transport, String key, String prompt) async {
  final client = MimoClient(
    config: MimoClientConfig(apiKey: key),
    httpClient: transport,
    closeHttpClient: false,
  );
  try {
    return await client.generateText(prompt);
  } finally {
    client.dispose();
  }
}
```

The owner calls `transport.close()` after all borrowers finish. Always dispose the SDK client, even when borrowing. It cannot send after disposal and always closes a transport it created itself. Standalone `OpenAIService` and `AnthropicService` still accept `client:` and close it on disposal.

## Changes since 0.4.0

### Errors, diagnostics and retries (0.5)

- Handle `MimoInvalidResponseException` for malformed JSON or SSE payloads from Chat, Messages and Responses. Provider error payloads can raise `MimoApiException` even with HTTP 200. Update handlers that caught raw decoding errors. Speech errors redact payloads.
- `MimoRateLimitException.retryAfter` moved to `MimoException`. Existing reads and the rate-limit constructor argument still work. The base also exposes nullable `requestId` and `errorCode`. For timeouts inspect `MimoNetworkException.phase` (`headers` or `body`). Use `MimoClientConfig.onDiagnostic` for attempt, status, retry and timeout events. Keep exceptions, headers and payloads out of logs.
- `maxRetries` still defaults to zero. Each extra attempt can cost money. Only HTTP 429, 502, 503 and 504 qualify before output. `isRetryable` checks status alone. Network errors and partial streams are never replayed automatically. `Retry-After` seconds or HTTP dates now take precedence up to 60 seconds. Longer delays surface the error immediately. Missing or invalid hints use exponential backoff from 100 to 1600 ms.

### Text, speech and tool fragments (0.5)

- `MimoClient.withApiKey`, `generateText` and `streamText` simplify one prompt. Both text methods default to `mimo-v2.6-flash`. For manual history use `response.text` or `chatStream(request).textDeltas()`. All select choice index 0. With no plain text, `text` is null, `generateText` throws `MimoInvalidResponseException` and the stream emits no text. For speech, a nonblank `tts(modelId: ...)` overrides the enum.
- For streamed tools, feed `delta.toolCallDeltas` in order to one `OpenAIToolCallAccumulator` per choice. Legacy `delta.toolCalls` skips incomplete fields and can still contain partial JSON. After normal completion call `finish()`, then `call.function.parseArguments()`. Invalid or non-object JSON throws `FormatException`. Legacy `parsedArguments` masks failures as an empty map.

### Collection and sessions (0.6)

- `await client.chatStream(request).collect()` reads through trailing usage, keeping all choices, reasoning, tool calls and single-choice audio. Missing usage stays null. Check `finishReason` for `length` even when collection succeeds. For live output, pass every chunk to `OpenAIChatAccumulator.add` in the same listener and call `finish()` once after normal completion.
- With `client.startChat(maxHistoryTurns: 2)` send only the new prompt. Retained pairs are resent and can increase cost. `sendMessage` and `sendMessageStream` commit both messages only on success with nonblank assistant text at choice 0 and `stop`. On cancellation, error or truncation discard the preview. History stays unchanged. Protect `exportHistory()`, which can include reasoning, and reapply session options when calling `restoreHistory`.

### JSON and local tools (0.7)

- `generateObject<T>` requests one JSON object. Refused, truncated, fenced or non-object answers fail with `MimoInvalidResponseException` before `fromJson` runs. Validate fields in the converter. Its errors propagate unchanged.
- Only opt into local execution with trusted `MimoTool` callbacks passed to `generateText`. The SDK checks each batch for registered functions, unique call IDs and JSON object arguments before sequential execution. Enforce schema, authorization and timeouts yourself. Never evaluate model output as code. Only return data you can send to MiMo.
- `maxSteps` counts model requests including the final reply (default 5). Each may be billed. A run allows at most 32 callbacks. Budget, callback or result encoding failures raise `MimoToolException`. Side effects cannot be rolled back.

### Flutter and the backend (0.8)

The [offline Flutter demo](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo) uses a separate loopback backend. Keep keys and tool permissions on a trusted server. Authenticate users, validate uploads and enforce quotas before forwarding requests. Live use can send conversation history and media to MiMo and incur charges.

## Compatibility in 1.x

Import `package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart`. All public exports, including `OpenAIService`, `AnthropicService`, `AnthropicSseData` and `JsonExtractor`, follow semantic versioning. Patch releases provide compatible fixes, minor releases can add features and breaking changes require a major release. Direct `src/` imports are outside this promise.

Minor versions may add enum values. Provide a fallback or update exhaustive switches. Existing `MimoModel` IDs and indices are retained in 1.0. Store string IDs and pass them directly for Chat, Messages and Responses. The V2 deprecation messages recommend V2.6 Pro for Pro, V2.6 Flash for Omni or Flash, and V2.5 TTS for speech. The server determines model availability, supported options and account access independently of SDK releases.

See the [task examples](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/README.md#choose-a-task) and [changelog](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CHANGELOG.md).
