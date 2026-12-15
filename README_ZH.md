![靛蓝星空下，青色声波连接代码括号与对话气泡](.github/assets/mimo-community.svg)

# MiMo 社区 SDK · Dart 与 Flutter

[English](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/README.md) · **简体中文**

[![pub.dev 版本](https://img.shields.io/pub/v/mimo_flutter_sdk_community?label=pub.dev&color=087f8c)](https://pub.dev/packages/mimo_flutter_sdk_community)
[![持续集成状态](https://github.com/nervouna/mimo_flutter_sdk_community/actions/workflows/architecture.yml/badge.svg?branch=main)](https://github.com/nervouna/mimo_flutter_sdk_community/actions/workflows/architecture.yml)
[![支持的 Dart SDK](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fmimo_flutter_sdk_community&query=%24.latest.pubspec.environment.sdk&label=Dart&color=126aa0)](https://dart.dev/get-dart)
[![许可证](https://img.shields.io/github/license/nervouna/mimo_flutter_sdk_community?color=55516e)](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/LICENSE)

由社区维护的[小米 MiMo](https://platform.xiaomimimo.com/) **非官方** Dart 客户端。支持流式对话、工具调用、语音合成与转写，可使用 Responses API、OpenAI 兼容接口和 Anthropic 兼容接口。

[快速上手](#快速上手) · [模型](#支持的模型) · [API 参考](https://pub.dev/documentation/mimo_flutter_sdk_community/latest/) · [示例](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/example) · [更新日志](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CHANGELOG.md) · [获取帮助](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SUPPORT.md)

## 安装

在 Dart 项目中运行以下命令。

```sh
dart pub add mimo_flutter_sdk_community
```

Flutter 项目使用 `flutter pub add mimo_flutter_sdk_community`。如需手动指定版本范围，将以下内容加入 `pubspec.yaml`，再运行 `dart pub get` 或 `flutter pub get`。

```yaml
dependencies:
  mimo_flutter_sdk_community: ^0.4.0
```

## 快速上手

在可信后端将代码保存为 `bin/hello.dart`。设置服务端环境变量 `MIMO_API_KEY` 后，运行 `dart run bin/hello.dart`。示例会发送一次可能收费的请求。**密钥仅保存在服务端。** Flutter 应用应通过后端发起请求，切勿将密钥打包进客户端。

```dart
import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

Future<void> main() async {
  final key = Platform.environment['MIMO_API_KEY']?.trim();
  if (key == null || key.isEmpty) {
    throw StateError('Set MIMO_API_KEY before running this example.');
  }

  final client = MimoClient(config: MimoClientConfig(apiKey: key));
  try {
    final response = await client.chat(OpenAIChatRequest(
      model: MimoModel.mimoV26Flash.id,
      messages: [OpenAIMessage.user('请用一句话打个招呼。')],
    ));
    for (final choice in response.choices) {
      stdout.writeln(choice.message.content);
    }
  } finally {
    client.dispose();
  }
}
```

可运行示例 · [对话与流式输出](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/mimo_flutter_sdk_community_example.dart) · [Responses](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/responses.dart) · [语音合成与识别](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/speech.dart)

## 功能特性

| 功能 | OpenAI 接口 | Anthropic 接口 |
|------|:-:|:-:|
| 对话补全 | ✅ | ✅ |
| Responses API | ✅ | — |
| 流式输出 (SSE) | ✅ | ✅ |
| 工具调用 | ✅ | ✅ |
| 联网搜索 | ✅ | — |
| 图片理解 | ✅ | ✅ |
| 视频理解 | ✅ | — |
| 音频理解 | ✅ | — |
| 语音合成 (TTS) | ✅ | — |
| 语音识别 (ASR) | ✅ | — |
| 结构化输出 | ✅ | — |
| 思考模式 | ✅ | ✅ |

## 支持的模型

| 枚举值 | 模型 ID | 说明 |
|--------|---------|------|
| `MimoModel.mimoV26Pro` | `mimo-v2.6-pro` | 推理 |
| `MimoModel.mimoV26Flash` | `mimo-v2.6-flash` | Flash 对话 |
| `MimoModel.mimoV26ProUltraSpeed` | `mimo-v2.6-pro-ultraspeed` | Pro UltraSpeed 对话 |
| `MimoModel.mimoV25Tts` | `mimo-v2.5-tts` | 语音合成 |
| `MimoModel.mimoV25Asr` | `mimo-v2.5-asr` | 语音识别 |

从 0.2.0 升级时，请在穷举式 switch 中补上 `MimoModel.mimoV25Asr`。已有语音合成调用的默认行为保持不变。

从 0.1.0 升级时，建议将 V2 Pro 换成 V2.6 Pro，Omni 或 Flash 换成 V2.6 Flash，语音合成换成 V2.5 TTS。已弃用的枚举保留原有 ID 和索引。请同步更新穷举式 switch 和直接写入的模型 ID。对话请求仍可传字符串，具体功能取决于模型和账号权限。

## 使用方法

### Responses API

`ResponsesRequest` 的 `input` 接受字符串或由 JSON 对象组成的输入列表。可通过 `instructions` 指定要求，通过 `tools` 和 `toolChoice` 设置工具调用，或通过 `text` 配置结构化输出。需要对话历史时，请将历史内容放入输入列表。SDK 不支持 `previous_response_id` 和 `background`。

应用中可选择以下一种调用方式。运行 `dart example/responses.dart` 时，[后端示例](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/responses.dart) 会发送两次请求，可能分别计费。缺少 `MIMO_API_KEY` 时会跳过。

```dart
final request = ResponsesRequest(
  model: MimoModel.mimoV26Flash.id,
  input: 'Say hello in two words.',
  reasoningEffort: 'none',
  maxOutputTokens: 32,
);
final result = await client.responses(request);
stdout.writeln(result.outputText);

await for (final event in client.responsesStream(request)) {
  final delta = event.delta;
  if (event.type == 'response.output_text.delta' && delta != null) {
    stdout.write(delta);
  }
}
```

`result.outputText` 仅拼接 `output_text` 文本块。请通过 `result.output` 读取函数调用。原始 JSON 保留了用量等额外字段，流式事件的原始数据可通过 `event.raw` 读取。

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
  instructions: '请用普通话清晰地朗读。',
  voiceId: 'mimo_default',
  format: TtsAudioFormat.wav,
);

await File('output.wav').writeAsBytes(audioBytes);
```

可用 `instructions` 指定朗读方式。预设音色 ID `voiceId` 优先于 `voice` 枚举。两个参数均可省略，传入时不能为空白字符串。

### 语音识别 (ASR)

将上例生成的 WAV 字节直接传入 `transcribe()`。SDK 负责将音频编码后发给 `mimo-v2.5-asr`，并以字符串返回转写结果。

```dart
final transcript = await client.transcribe(
  audio: audioBytes,
  format: AsrAudioFormat.wav,
  language: AsrLanguage.zh,
);
stdout.writeln(transcript);
```

根据文件格式选择 `AsrAudioFormat.wav`（默认）或 `AsrAudioFormat.mp3`。音频经 Base64 编码后不得超过 10 MiB。`language` 可省略，也可选择 `AsrLanguage.auto`（自动识别）、`AsrLanguage.zh`（中文）或 `AsrLanguage.en`（英文）。

在后端设置 `MIMO_API_KEY` 后，运行 `dart example/speech.dart` 即可体验合成与转写。缺少密钥时会跳过示例。两次调用均可能收费。文本和音频会发送至 MiMo，请只上传已获授权分享的录音，避免将私密转写结果记入日志。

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
    connectTimeout: Duration(seconds: 30),
    maxRetries: 0,
    receiveTimeout: Duration(seconds: 120),   // 默认值
    headers: {'X-Custom': 'value'},           // 可选
  ),
);
```

### 从 0.3.0 升级

现有对话调用方式可以保留。对于耗时较长的请求，请检查以下设置。

- `connectTimeout` 从发送请求计时，直至收到响应头。`receiveTimeout` 限制响应体连续无数据的时长，也适用于 SSE 和错误响应体。两种超时均抛出 `MimoNetworkException`。
- 取消 SSE 订阅或用 `break` 退出 `await for` 循环即可停止读取底层数据流。
- `maxRetries` 默认为零。启用后，仅在尚未交付输出且收到 HTTP 429、502、503 或 504 时重试。网络故障或已开始输出的流不会自动重放。重复请求可能再次计费。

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

在仓库根目录运行。通过环境变量注入 `MIMO_API_KEY`，并将 `MIMO_BASE_URL` 显式设为可信 HTTPS 源地址。请勿包含 `/v1` 等路径、凭据、查询参数或片段。缺少任一变量时会跳过检查。运行时会实际调用 OpenAI 兼容接口、Anthropic 兼容接口、Responses 的两种模式和语音服务，可能产生费用。语音检查会先合成一段 WAV 音频，再转写这段音频。

```sh
MIMO_BASE_URL=https://api.xiaomimimo.com dart tool/live_check.dart
```

## 环境要求

- Dart SDK >= 3.0.0
- 有效的 Xiaomi MiMo API key，前往 [platform.xiaomimimo.com](https://platform.xiaomimimo.com/) 获取

CI 在 Dart 3.0.0 和稳定版上运行测试。稳定版任务还会执行静态分析和导入边界检查，并将 `lib/` 的 LCOV 覆盖率报告上传为 GitHub Actions 构件。

## 社区

- [获取帮助](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SUPPORT.md) · [报告缺陷](https://github.com/nervouna/mimo_flutter_sdk_community/issues/new?template=bug_report.yml) · [提出功能建议](https://github.com/nervouna/mimo_flutter_sdk_community/issues/new?template=feature_request.yml)
- [贡献指南](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CONTRIBUTING.md) · [行为准则](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CODE_OF_CONDUCT.md)
- [安全政策](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SECURITY.md) · [私下报告安全漏洞](https://github.com/nervouna/mimo_flutter_sdk_community/security/advisories/new)

提交公开反馈前，请移除密钥、私密请求内容、录音及转写文本。

## 许可证

[WTFPL](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/LICENSE)
