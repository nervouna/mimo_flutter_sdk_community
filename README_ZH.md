# MiMo Flutter SDK Community

[English](README.md)

基于纯 Dart 的 [小米 MIMO](https://platform.xiaomimimo.com/) 大语言模型 API 客户端。

兼容 **OpenAI** 和 **Anthropic** 两种接口格式，支持流式输出、工具调用、多模态输入、TTS、思考模式等能力。

## 功能特性

| 功能 | OpenAI 接口 | Anthropic 接口 |
|------|:-:|:-:|
| 对话补全 | ✅ | ✅ |
| 流式输出 (SSE) | ✅ | ✅ |
| 工具调用 | ✅ | ✅ |
| 联网搜索 | ✅ | — |
| 图片理解 | ✅ | ✅ |
| 视频理解 | ✅ | — |
| 音频理解 | ✅ | — |
| 语音合成 (TTS) | ✅ | — |
| 结构化输出 | ✅ | — |
| 思考模式 | ✅ | ✅ |

## 支持的模型

| 枚举值 | 模型 ID | 说明 |
|--------|---------|------|
| `MimoModel.mimoV26Pro` | `mimo-v2.6-pro` | 推理 |
| `MimoModel.mimoV26Flash` | `mimo-v2.6-flash` | Flash 对话 |
| `MimoModel.mimoV26ProUltraSpeed` | `mimo-v2.6-pro-ultraspeed` | Pro UltraSpeed 对话 |
| `MimoModel.mimoV25Tts` | `mimo-v2.5-tts` | 语音合成 |

从 0.1.0 升级时，建议将 V2 Pro 换成 V2.6 Pro，Omni 或 Flash 换成 V2.6 Flash，语音合成换成 V2.5 TTS。已弃用的枚举保留原有 ID 和索引。请同步更新穷举式 switch 和直接写入的模型 ID。对话请求仍可传字符串，具体功能取决于模型和账号权限。

## 安装

```yaml
# pubspec.yaml
dependencies:
  mimo_flutter_sdk_community: ^0.2.0
```

```sh
dart pub get
```

## 快速上手

请在可信后端运行以下 Dart 示例，通过进程环境变量注入 `MIMO_API_KEY`。Flutter 客户端应通过后端发起请求，切勿将密钥打包进应用。

```dart
import 'dart:io';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

Future<void> main() async {
  final client = MimoClient(
    config: MimoClientConfig(apiKey: Platform.environment['MIMO_API_KEY']!),
  );
  try {
    // 非流式调用
    final response = await client.chat(OpenAIChatRequest(
      model: MimoModel.mimoV26Pro.id,
      messages: [OpenAIMessage.user('你好，你是谁？')],
    ));
    print(response.choices.first.message.content);

    // 流式调用
    await for (final chunk in client.chatStream(OpenAIChatRequest(
      model: MimoModel.mimoV26Pro.id,
      messages: [OpenAIMessage.user('讲个故事')],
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

## 使用方法

### OpenAI 接口

```dart
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [
    OpenAIMessage.system('你是一个 Flutter 工程师。'),
    OpenAIMessage.user('什么是 Flutter？'),
  ],
  temperature: 0.7,
  maxCompletionTokens: 1024,
));
```

### Anthropic 接口

```dart
final response = await client.messages(AnthropicMessagesRequest(
  model: MimoModel.mimoV26Pro.id,
  maxTokens: 1024,
  system: '你是一个 Flutter 工程师。',
  messages: [
    AnthropicMessage.user('什么是 Flutter？'),
  ],
));
```

### 流式输出

```dart
// OpenAI
await for (final chunk in client.chatStream(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('写一首关于 Dart 的诗')],
))) {
  if (chunk.choices.isEmpty) continue;
  final delta = chunk.choices.first.delta;
  if (delta.content != null) stdout.write(delta.content);
}

// Anthropic
await for (final event in client.messagesStream(AnthropicMessagesRequest(
  model: MimoModel.mimoV26Pro.id,
  maxTokens: 256,
  messages: [AnthropicMessage.user('写一首关于 Dart 的诗')],
))) {
  if (event is AnthropicContentBlockDeltaEvent) {
    final delta = event.delta;
    if (delta is AnthropicTextDelta) stdout.write(delta.text);
  }
}
```

### 工具调用

```dart
final tools = [
  OpenAITool.function(
    name: 'get_weather',
    description: '获取指定城市的当前天气',
    parameters: {
      'type': 'object',
      'properties': {
        'city': {'type': 'string', 'description': '城市名称'},
      },
      'required': ['city'],
    },
  ),
];

final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('北京今天天气怎么样？')],
  tools: tools,
));

final choice = response.choices.first;
if (choice.message.toolCalls != null) {
  for (final call in choice.message.toolCalls!) {
    print('调用: ${call.function.name}(${call.function.arguments})');
  }
}
```

### 图片理解

使用 Base64 输入时，请导入 `dart:convert`。

```dart
// 图片 URL
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Flash.id,
  messages: [
    OpenAIMessage.userContent([
      OpenAIMessageContent.text('描述这张图片'),
      OpenAIMessageContent.imageUrl('https://example.com/photo.jpg'),
    ]),
  ],
));

// Base64 图片
final base64Data = base64Encode(await File('photo.png').readAsBytes());
final imageResponse = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Flash.id,
  messages: [
    OpenAIMessage.userContent([
      OpenAIMessageContent.text('描述这张图片'),
      OpenAIMessageContent.imageBase64(base64Data, 'image/png'),
    ]),
  ],
));
```

### 联网搜索

```dart
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('今天有什么新闻？')],
  tools: [OpenAITool.webSearch()],
));
```

### 语音合成 (TTS)

默认模型为 `mimo-v2.5-tts`。客户端将文本作为 assistant 消息发送到对话补全接口，并解码 `choices[0].message.audio.data`。返回的字节可直接写入文件。以下示例使用默认音色（`mimo_default`）和 WAV 格式。

```dart
final audioBytes = await client.tts(
  input: '你好，这是 MiMo 语音合成。',
  voice: TtsVoice.mimoDefault,
  format: TtsAudioFormat.wav,
);

await File('output.wav').writeAsBytes(audioBytes);
```

### 思考模式

```dart
// OpenAI
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [OpenAIMessage.user('25 * 47 等于多少？')],
  thinking: OpenAIThinkingConfig.enabled(),
));

final message = response.choices.first.message;
if (message.reasoningContent != null) {
  print('思考过程: ${message.reasoningContent}');
}
print('回答: ${message.content}');

// Anthropic
final anthropicResponse = await client.messages(AnthropicMessagesRequest(
  model: MimoModel.mimoV26Pro.id,
  maxTokens: 2048,
  messages: [AnthropicMessage.user('25 * 47 等于多少？')],
  thinking: AnthropicThinkingConfig.enabled(budgetTokens: 1024),
));
```

### 结构化输出

```dart
final response = await client.chat(OpenAIChatRequest(
  model: MimoModel.mimoV26Pro.id,
  messages: [
    OpenAIMessage.user(
      '列出 3 种编程语言，返回 JSON：'
      '{"languages": [{"name": "...", "year": 1990}]}',
    ),
  ],
  responseFormat: OpenAIResponseFormat.jsonObject(),
));
```

## 配置

```dart
final client = MimoClient(
  config: MimoClientConfig(
    apiKey: Platform.environment['MIMO_API_KEY']!,
    baseUrl: 'https://api.xiaomimimo.com',  // 默认值
    defaultFormat: MimoApiFormat.openai,      // 默认值
    receiveTimeout: Duration(seconds: 120),   // 默认值
    headers: {'X-Custom': 'value'},           // 可选
  ),
);
```

## 错误处理

所有 API 错误均为 `MimoException` 的子类，按 HTTP 状态码分类：

```dart
try {
  final response = await client.chat(request);
} on MimoAuthenticationException catch (e) {
  // 401 — API key 无效
} on MimoRateLimitException catch (e) {
  // 429 — 触发限流，e.retryAfter 包含建议重试间隔
} on MimoApiException catch (e) {
  // 400/403 — 请求参数有误
} on MimoServerException catch (e) {
  // 5xx — 服务端异常
} on MimoNetworkException catch (e) {
  // 网络不通
} on MimoException catch (e) {
  // 其他未预期的错误
}
```

## 可选的在线验证

在仓库根目录运行。通过环境变量注入 `MIMO_API_KEY`，并将 `MIMO_BASE_URL` 显式设为可信 HTTPS 源地址。请勿包含 `/v1` 等路径、凭据、查询参数或片段。缺少任一变量时会跳过检查。运行时会实际调用 OpenAI 兼容接口、Anthropic 兼容接口和语音合成服务，可能产生费用。

```sh
MIMO_BASE_URL=https://api.xiaomimimo.com dart tool/live_check.dart
```

## 环境要求

- Dart SDK >= 3.0.0
- 有效的 Xiaomi MIMO API key，前往 [platform.xiaomimimo.com](https://platform.xiaomimimo.com/) 获取

## 许可证

[WTFPL](LICENSE)
