# MiMo Flutter SDK Community

[中文文档](README_ZH.md)

Pure Dart client for the [Xiaomi MIMO](https://platform.xiaomimimo.com/) large language model API.

Supports both **OpenAI-compatible** and **Anthropic-compatible** endpoints, streaming, tool use, multimodal inputs, TTS, and thinking mode.

## Features

| Feature | OpenAI endpoint | Anthropic endpoint |
|---------|:-:|:-:|
| Chat completion | ✅ | ✅ |
| Streaming (SSE) | ✅ | ✅ |
| Function calling | ✅ | ✅ |
| Web search | ✅ | — |
| Image understanding | ✅ | ✅ |
| Video understanding | ✅ | — |
| Audio understanding | ✅ | — |
| Text-to-speech (TTS) | ✅ | — |
| Structured output | ✅ | — |
| Thinking mode | ✅ | ✅ |

## Supported models

| Enum | Model ID | Description |
|------|----------|-------------|
| `MimoModel.mimoV26Pro` | `mimo-v2.6-pro` | Reasoning |
| `MimoModel.mimoV26Flash` | `mimo-v2.6-flash` | Flash chat |
| `MimoModel.mimoV26ProUltraSpeed` | `mimo-v2.6-pro-ultraspeed` | Pro UltraSpeed chat |
| `MimoModel.mimoV25Tts` | `mimo-v2.5-tts` | Speech synthesis |

When migrating from 0.1.0, use V2.6 Pro for V2 Pro, V2.6 Flash for Omni or Flash, and V2.5 TTS for speech. The deprecated constants retain their original IDs and indices. Update exhaustive switches and any literal model IDs. Chat requests still accept strings. Feature availability depends on the model and account.

## Installation

```yaml
# pubspec.yaml
dependencies:
  mimo_flutter_sdk_community: ^0.2.0
```

```sh
dart pub get
```

## Quick start

Run this Dart example on a trusted backend. Supply `MIMO_API_KEY` through the process environment. Never embed a provider key in a Flutter app. Route app requests through your backend.

```dart
import 'dart:io';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

Future<void> main() async {
  final client = MimoClient(
    config: MimoClientConfig(apiKey: Platform.environment['MIMO_API_KEY']!),
  );
  try {
    // Non-streaming
    final response = await client.chat(OpenAIChatRequest(
      model: MimoModel.mimoV26Pro.id,
      messages: [OpenAIMessage.user('Hello, who are you?')],
    ));
    print(response.choices.first.message.content);

    // Streaming
    await for (final chunk in client.chatStream(OpenAIChatRequest(
      model: MimoModel.mimoV26Pro.id,
      messages: [OpenAIMessage.user('Tell me a story')],
    ))) {
      if (chunk.choices.isEmpty) continue;
      final delta = chunk.choices.first.delta;
      if (delta.content != null) {
        stdout.write(delta.content);
      }
    }
  } finally {
    client.dispose();
  }
}
```

## Usage

### OpenAI-compatible API

```dart
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [
    OpenAIMessage.system('You are a helpful assistant.'),
    OpenAIMessage.user('What is Flutter?'),
  ],
  temperature: 0.7,
  maxCompletionTokens: 1024,
));
```

### Anthropic-compatible API

```dart
final response = await client.messages(AnthropicMessagesRequest(
  model: MimoModel.mimoV26Pro.id,
  maxTokens: 1024,
  system: 'You are a helpful assistant.',
  messages: [
    AnthropicMessage.user('What is Flutter?'),
  ],
));
```

### Streaming

```dart
// OpenAI streaming
await for (final chunk in client.chatStream(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('Write a haiku about Dart')],
))) {
  if (chunk.choices.isEmpty) continue;
  final delta = chunk.choices.first.delta;
  if (delta.content != null) stdout.write(delta.content);
}

// Anthropic streaming
await for (final event in client.messagesStream(AnthropicMessagesRequest(
  model: MimoModel.mimoV26Pro.id,
  maxTokens: 256,
  messages: [AnthropicMessage.user('Write a haiku about Dart')],
))) {
  if (event is AnthropicContentBlockDeltaEvent) {
    final delta = event.delta;
    if (delta is AnthropicTextDelta) stdout.write(delta.text);
  }
}
```

### Function calling

```dart
final tools = [
  OpenAITool.function(
    name: 'get_weather',
    description: 'Get the current weather in a given city',
    parameters: {
      'type': 'object',
      'properties': {
        'city': {'type': 'string', 'description': 'The city name'},
      },
      'required': ['city'],
    },
  ),
];

final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('What is the weather in Beijing?')],
  tools: tools,
));

final choice = response.choices.first;
if (choice.message.toolCalls != null) {
  for (final call in choice.message.toolCalls!) {
    print('Call: ${call.function.name}(${call.function.arguments})');
  }
}
```

### Multimodal (image understanding)

For Base64 input, import `dart:convert`.

```dart
// Image URL
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Flash.id,
  messages: [
    OpenAIMessage.userContent([
      OpenAIMessageContent.text('Describe this image'),
      OpenAIMessageContent.imageUrl('https://example.com/photo.jpg'),
    ]),
  ],
));

// Base64 image
final base64Data = base64Encode(await File('photo.png').readAsBytes());
final imageResponse = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Flash.id,
  messages: [
    OpenAIMessage.userContent([
      OpenAIMessageContent.text('Describe this image'),
      OpenAIMessageContent.imageBase64(base64Data, 'image/png'),
    ]),
  ],
));
```

### Web search

```dart
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('What happened today?')],
  tools: [OpenAITool.webSearch()],
));
```

### Text-to-speech (TTS)

The default model is `mimo-v2.5-tts`. The client submits the text as an assistant message to chat completions and decodes `choices[0].message.audio.data`. Write the returned bytes directly. This example selects the default voice (`mimo_default`) and WAV output.

```dart
final audioBytes = await client.tts(
  input: 'Hello, this is MiMo TTS.',
  voice: TtsVoice.mimoDefault,
  format: TtsAudioFormat.wav,
);

await File('output.wav').writeAsBytes(audioBytes);
```

### Thinking mode

```dart
// OpenAI
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('Solve: what is 25 * 47?')],
  thinking: OpenAIThinkingConfig.enabled(),
));

final message = response.choices.first.message;
if (message.reasoningContent != null) {
  print('Thinking: ${message.reasoningContent}');
}
print('Answer: ${message.content}');

// Anthropic
final anthropicResponse = await client.messages(AnthropicMessagesRequest(
  model: MimoModel.mimoV26Pro.id,
  maxTokens: 2048,
  messages: [AnthropicMessage.user('Solve: what is 25 * 47?')],
  thinking: AnthropicThinkingConfig.enabled(budgetTokens: 1024),
));
```

### Structured output

```dart
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [
    OpenAIMessage.user(
      'List 3 programming languages. Return JSON: '
      '{"languages": [{"name": "...", "year": 1990}]}',
    ),
  ],
  responseFormat: OpenAIResponseFormat.jsonObject(),
));
```

## Configuration

```dart
final client = MimoClient(
  config: MimoClientConfig(
    apiKey: Platform.environment['MIMO_API_KEY']!,
    baseUrl: 'https://api.xiaomimimo.com',  // default
    defaultFormat: MimoApiFormat.openai,      // default
    receiveTimeout: Duration(seconds: 120),   // default
    headers: {'X-Custom': 'value'},           // optional
  ),
);
```

## Error handling

All API errors are thrown as typed exceptions inheriting from `MimoException`:

```dart
try {
  final response = await client.chat(request);
} on MimoAuthenticationException catch (e) {
  // 401 — invalid API key
} on MimoRateLimitException catch (e) {
  // 429 — rate limited, check e.retryAfter
} on MimoApiException catch (e) {
  // 400/403 — bad request
} on MimoServerException catch (e) {
  // 5xx — server error
} on MimoNetworkException catch (e) {
  // network connectivity issue
} on MimoException catch (e) {
  // catch-all
}
```

## Optional live checks

From the repository root, inject `MIMO_API_KEY` into the environment and set `MIMO_BASE_URL` to a trusted HTTPS origin only. Omit paths such as `/v1`, credentials, queries and fragments. Without either variable the check skips. Running it makes real OpenAI-compatible, Anthropic-compatible and speech requests that can incur charges.

```sh
MIMO_BASE_URL=https://api.xiaomimimo.com dart tool/live_check.dart
```

## Requirements

- Dart SDK >= 3.0.0
- A valid Xiaomi MIMO API key from [platform.xiaomimimo.com](https://platform.xiaomimimo.com/)

## License

[WTFPL](LICENSE)
