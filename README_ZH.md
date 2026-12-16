![靛蓝星空下，青色声波连接代码括号与对话气泡](.github/assets/mimo-community.svg)

# MiMo 社区 SDK · Dart 与 Flutter

[English](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/README.md) · **简体中文**

[![pub.dev 版本](https://img.shields.io/pub/v/mimo_flutter_sdk_community?label=pub.dev&color=087f8c)](https://pub.dev/packages/mimo_flutter_sdk_community)
[![持续集成状态](https://github.com/nervouna/mimo_flutter_sdk_community/actions/workflows/architecture.yml/badge.svg?branch=main)](https://github.com/nervouna/mimo_flutter_sdk_community/actions/workflows/architecture.yml)
[![支持的 Dart SDK](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpub.dev%2Fapi%2Fpackages%2Fmimo_flutter_sdk_community&query=%24.latest.pubspec.environment.sdk&label=Dart&color=126aa0)](https://dart.dev/get-dart)
[![许可证](https://img.shields.io/github/license/nervouna/mimo_flutter_sdk_community?color=55516e)](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/LICENSE)

由社区维护的[小米 MiMo](https://platform.xiaomimimo.com/) **非官方** Dart 客户端。支持流式对话、工具调用、语音合成与转写，可使用 Responses API、OpenAI 兼容接口和 Anthropic 兼容接口。

[快速上手](#快速上手) · [升级到 1.0](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION_ZH.md) · [模型](#支持的模型) · [API 参考](https://pub.dev/documentation/mimo_flutter_sdk_community/latest/) · [示例](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/example) · [更新日志](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CHANGELOG.md) · [获取帮助](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SUPPORT.md)

## 安装

SDK 只需 Dart 3。在可信后端的 Dart 项目根目录运行以下命令。新建项目时，先运行 `dart create -t console mimo_demo`，再运行 `cd mimo_demo`。

```sh
dart pub add mimo_flutter_sdk_community
```

也可在项目的 `pubspec.yaml` 中添加以下依赖，然后运行 `dart pub get`。

```yaml
dependencies:
  mimo_flutter_sdk_community: ^1.1.0
```

没有密钥也可以直接体验 [Flutter 离线示例](#flutter-集成)。

## 快速上手

在可信后端将代码保存为 `bin/hello.dart`。设置服务端环境变量 `MIMO_API_KEY` 后，运行 `dart run bin/hello.dart`。示例会发送一次可能收费的请求。**密钥仅保存在服务端。** Flutter 应用应通过后端发起请求，切勿将密钥打包进客户端。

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

`generateText` 通过 OpenAI 对话接口默认使用 `mimo-v2.6-flash`。传入 `model: MimoModel.latestPro.id` 或其他非空白字符串 ID 即可切换。两个文本助手都接受 `system`、`temperature` 和 `maxCompletionTokens`。提示词或模型 ID 为空白时在本地报错。

## 稳定 API

按上例导入 `package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart`。该入口导出的所有公开 API 都遵循语义化版本规范，包括 `OpenAIService`、`AnthropicService`、`AnthropicSseData` 和 `JsonExtractor` 等高级 API。破坏性变更需要升级主版本号。直接导入 `src/` 访问的内部实现不在兼容承诺范围内。

次版本可能增加枚举值。请在 switch 中提供兜底分支，或在升级时检查穷举式 switch。持久化时请保存模型 ID 字符串，避免依赖枚举索引。新 ID 还未加入 `MimoModel` 时也可以直接传入。模型可用性、支持的选项和账号权限由服务端独立决定。

## 按任务选择接口

在仓库根目录先运行 `dart pub get`，再运行 `dart example/chat.dart`，或换成下表中的文件。密钥缺失或为空白时会正常跳过。除特别说明外，设置密钥后每次运行可能产生一次请求费用。请仅使用可向 MiMo 分享的输入。

| 任务 | 接口 | 示例和可选参数 |
|---|---|---|
| 单次提问 | `generateText` | [mimo_flutter_sdk_community_example.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/mimo_flutter_sdk_community_example.dart) |
| 对话历史与用量 | `chat` | [chat.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/chat.dart) |
| 逐段输出或汇总回复 | `streamText` / `collect()` | [streaming.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/streaming.dart) `--collect` |
| 两轮对话（可能计费两次） | `startChat` | [conversation.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/conversation.dart) `--cancel` |
| 描述本地 PNG（必须指定路径） | `imageBase64` | [vision.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/vision.dart) `photo.png` |
| 将 JSON 转成 Dart 对象 | `generateObject<T>` | [typed_object.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/typed_object.dart) |
| 调用本地函数并获取回复（最多两次计费请求） | `generateText` | [local_tool.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/local_tool.dart) |
| 检查工具调用 | `chat` / `chatStream` | [tools.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/tools.dart) `--stream` |
| 推理 | `OpenAIThinkingConfig` | [thinking.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/thinking.dart) |
| JSON 对象 | `OpenAIResponseFormat` | [structured_output.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/structured_output.dart) |
| Anthropic 内容块 | `messages` / `messagesStream` | [anthropic.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/anthropic.dart) `--stream` / `--thinking` / `--tools` |
| 联网搜索 | `OpenAITool.webSearch()` | [search.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/search.dart) |
| 合成 WAV，可选识别 | `tts` / `transcribe` | [speech.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/speech.dart) `--save` / `--transcribe` |
| Responses 事件 | `responses` / `responsesStream` | [responses.dart](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/example/responses.dart) `--stream` |

视觉示例仅上传指定的 PNG。如需主动分享远程图片，可使用 `OpenAIMessageContent.imageUrl(url)`。搜索会启用服务端联网。语音数据默认只保留在内存中，`--save` 会覆盖 `output.wav`。`--transcribe` 会将 WAV 发回服务端，产生第二次可能计费的请求。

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

`MimoModel.latest` 是 `MimoModel.latestFlash` 的别名。下表中的别名都是当前 SDK 版本推荐的模型常量，无需联网查询。升级 SDK 可能改变别名指向，请查看变更日志。要固定模型，请传入版本化的 ID（如 `MimoModel.mimoV26Pro.id`）或具体的模型 ID 字符串。

| 版本化枚举值 | MimoModel 别名 | 模型 ID | 说明 |
|---|---|---|---|
| `MimoModel.mimoV26Pro` | `latestPro` | `mimo-v2.6-pro` | 推理 |
| `MimoModel.mimoV26Flash` | `latestFlash` | `mimo-v2.6-flash` | Flash 对话 |
| `MimoModel.mimoV26ProUltraSpeed` | `latestProUltraSpeed` | `mimo-v2.6-pro-ultraspeed` | Pro UltraSpeed 对话 |
| `MimoModel.mimoV25Tts` | `latestTts` | `mimo-v2.5-tts` | 语音合成 |
| `MimoModel.mimoV25Asr` | `latestAsr` | `mimo-v2.5-asr` | 语音识别 |

从 0.2.0 升级时，请在穷举式 switch 中补上 `MimoModel.mimoV25Asr`。已有语音合成调用的默认行为保持不变。

从 0.1.0 升级时，建议将 V2 Pro 换成 V2.6 Pro，Omni 或 Flash 换成 V2.6 Flash，语音合成换成 V2.5 TTS。已弃用的枚举保留原有 ID 和索引。请同步更新穷举式 switch 和直接写入的模型 ID。对话请求仍可传字符串，具体功能取决于模型和账号权限。

## 使用方法

### Responses API

`ResponsesRequest` 的 `input` 接受字符串或由 JSON 对象组成的输入列表。可通过 `instructions` 指定要求，通过 `tools` 和 `toolChoice` 设置工具调用，或通过 `text` 配置结构化输出。需要对话历史时，请将历史内容放入输入列表。SDK 不支持 `previous_response_id` 和 `background`。

`client.responses(request)` 返回的 `result.outputText` 仅拼接 `output_text` 文本块。函数调用见 `result.output`。使用 `client.responsesStream(request)` 时，转发 `response.output_text.delta` 事件的 `event.delta`。请勿公开 `event.raw`。

### 文本与流式输出

如需实时输出，将快速上手中的 `generateText` 调用替换为以下循环。

```dart
await for (final part in client.streamText('Count from one to five.')) {
  stdout.write(part);
}
```

如需携带历史消息，可构造 `OpenAIChatRequest`，从 `client.chat(request)` 读取可空的 `response.text`，或遍历 `client.chatStream(request).textDeltas()`。两者只取索引 0 的文本，跳过推理、工具和用量信息。没有纯文本时，`generateText` 抛出 `MimoInvalidResponseException`，文本流不输出片段。工具调用请读取原始分块，需要类型化内容块时可选 Anthropic Messages。

### 汇总流式回复

自行管理历史时可继续使用 `client.chatStream(request)`。它返回原始分块，不保存对话。需要完整回复时，用 `final reply = await client.chatStream(request).collect();` 一次性读取所有选项、工具调用、推理和末尾的用量。请检查各选项的 `finishReason`，达到令牌上限时仍可能返回结果。若要边显示边汇总，请在同一次监听中将每个分块传给 `OpenAIChatAccumulator.add`，正常结束后调用一次 `finish()`。

### 保存和恢复多轮对话

在可信后端运行 `dart example/conversation.dart`。两轮请求都可能计费。加上 `--cancel` 可在收到首段文本后取消第二轮，已发送的请求仍可能计费。如只体验第一轮及恢复过程，请在快速上手示例中添加 `import 'dart:convert';`，并将 `generateText` 所在行替换为以下代码。

```dart
final chat = client.startChat(maxHistoryTurns: 2);
await chat.sendMessage('Name a planet with rings.');
final saved = jsonEncode(chat.exportHistory());
final resumed = client.startChat(maxHistoryTurns: 2)
  ..restoreHistory(jsonDecode(saved));
stdout.writeln(resumed.history.length);
```

每个会话只在内存中保存历史。每次请求都会重发保留的消息，增加令牌用量。`maxHistoryTurns` 按用户和助手消息对淘汰最早的轮次，默认不限轮数。`history` 是只读快照。导出数据包含私密推理，切勿记录或展示，持久化时请加密并按用户隔离。恢复时重新设置系统提示和选项。消息角色或文本无效时，原历史保持不变。空闲时可用 `clear()` 清空会话。

`resumed.sendMessageStream(prompt)` 仅输出选项 0 的文本，只能监听一次。界面先显示临时文本，正常结束后再用 `resumed.history` 更新正式记录。两种发送方式都要求选项 0 包含非空白助手文本且 `finish_reason` 为 `stop`。达到令牌上限（`length`）会抛出 `MimoInvalidResponseException`，即使已显示部分文本也不会提交本轮。

停止按钮可在流结束前调用 `await subscription.cancel()`，其中 `subscription` 由 `listen` 返回。使用 `await for` 时也可用 `break`。取消或出错后丢弃临时文本，本轮问答均不写入历史。先等待完成或取消，再发送下一条消息、清空、恢复或释放客户端。

### 将 JSON 转成 Dart 对象

运行 `dart example/typed_object.dart`。`client.generateObject<City>(prompt: ..., fromJson: City.fromJson)` 启用 JSON 对象模式。选项 0 的回复被拒绝、截断或无法解析为单个 JSON 对象时，SDK 会在转换前抛出 `MimoInvalidResponseException`。示例在 `City.fromJson` 中检查 `city` 是否为非空白字符串。转换器抛出的异常会原样传出，请勿在异常中包含原始数据。需要自行解析时，参见 `structured_output.dart` 中的 `chat` 和 `OpenAIResponseFormat.jsonObject()`。

### 让模型调用本地函数

在可信后端运行 `dart example/local_tool.dart`。模型请求调用 `get_weather` 时，示例检查参数，只接受唯一字段 `city` 且值为 `Beijing`。函数在本地返回固定样例 `{"celsius":21}`，无需联网。SDK 将结果发回模型，`generateText` 返回最终文本。模型也可能直接回答。

- **费用**。`maxSteps` 按模型请求次数计算，默认 5 次。示例设为 2 次，首次请求和最终回复各占一次，都可能计费。一次请求可产生多个调用，每次运行最多执行 32 个回调。若没有剩余请求可提交结果，或整批调用超过剩余额度，SDK 会在执行该批前抛出 `MimoToolException`。
- **执行权限**。只有你为本次请求流程显式注册的 `MimoTool` 函数才会执行。SDK 在依次执行前对整批调用做结构检查，包括调用类型、唯一 ID、已注册名称和 JSON 对象参数。完整的 JSON Schema 校验、用户授权和超时控制由应用负责。回调或结果编码失败时，SDK 抛出 `MimoToolException` 并停止后续调用。已发生的副作用无法回滚，包括失败调用产生的副作用。
- **隐私**。只返回允许发给 MiMo 的文本或可编码为 JSON 的值。SDK 会将助手的 `tool_calls` 和随附的 `reasoning_content` 一起回传，再按调用 ID 附上工具结果。手动管理历史时也要保留这些字段。切勿记录推理、参数、结果或原始异常。类型转换和本地工具示例都通过 `runExample` 在密钥缺失或为空白时跳过，仅输出简短错误信息，并在 `finally` 中释放客户端。

### 手动检查工具参数

`dart example/tools.dart` 只检查调用，添加 `--stream` 可查看如何合并参数片段。两种模式都不会执行函数。

对完整调用使用 `call.function.parseArguments()`。它接受 `{}`，遇到无效 JSON 或非对象时抛出 `FormatException`。旧版 `parsedArguments` 在失败时返回空映射。执行前请校验工具名、参数结构和用户权限。

旧版 `toolCalls` 只保留当前事件中字段齐全的调用，参数仍可能是 JSON 片段。请为每个候选项创建一个 `OpenAIToolCallAccumulator`，按到达顺序将 `choice.delta.toolCallDeltas` 中的每个片段传给 `add`。它按工具索引合并片段，元数据冲突时抛出 `StateError`。

候选项正常结束后调用 `finish()`。缺少必要字段时会抛出 `StateError`。即使字段齐全，也要用 `parseArguments()` 检查 JSON。切勿执行不完整的调用。

### 语音合成 (TTS)

默认模型为 `mimo-v2.5-tts`。客户端将文本作为 assistant 消息发送到对话补全接口，并解码 `choices[0].message.audio.data`。返回的字节可直接写入文件。将快速上手中的 `generateText` 所在行替换为以下代码，即可用默认音色（`mimo_default`）合成 WAV 音频。此操作会覆盖 `output.wav`。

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
stdout.writeln(transcript.length);
```

根据文件格式选择 `AsrAudioFormat.wav`（默认）或 `AsrAudioFormat.mp3`。音频经 Base64 编码后不得超过 10 MiB。`language` 可省略，也可选择 `AsrLanguage.auto`（自动识别）、`AsrLanguage.zh`（中文）或 `AsrLanguage.en`（英文）。

TTS 的非空白 `modelId` 优先于 `model` 枚举。运行 `dart example/speech.dart --transcribe` 可体验两次调用。仅上传已获授权的录音，勿记录私密转写内容。

### Flutter 集成

按[离线教程](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo#中文指南)体验对话，无需 MiMo 账号。[Flutter 网页](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo/flutter_chat)只访问 `http://127.0.0.1:8787` 上的[本地 Dart 后端](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo/backend)，仅由后端调用 MiMo。

运行示例需要 Chrome 和支持 Web 的稳定版 Flutter。Flutter 自带 Dart。执行 `git clone https://github.com/nervouna/mimo_flutter_sdk_community.git`，在克隆后的仓库根目录打开两个终端。

**终端 1** 启动后端并保持运行。

```sh
cd demo/backend
dart pub get
dart run bin/server.dart
```

**终端 2** 启动界面。

```sh
cd demo/flutter_chat
flutter pub get
flutter run -d web-server --release --web-hostname=127.0.0.1 --web-port=7357 --no-web-resources-cdn
```

用 Chrome 打开 `http://127.0.0.1:7357`。后端默认为 **Offline demo**。发送提示词即可看到流式示例回复，可附一张不超过 1 MiB 的 PNG 或 JPEG。录音最长 60 秒，也可上传不超过 5 MiB 的 WAV 或 MP3 获取示例转写。播放回复可听到 WAV 提示音。

界面在内存中保留最近十轮完整问答并重发其文本，后端不保存历史。切换模式前请刷新页面或选择 **New conversation** 清空记录。如需在线体验，仅在后端环境中设置 `MIMO_API_KEY`，在终端 1 用 `dart run bin/server.dart --live` 重启后端并点击状态标记刷新。文本、历史、图片和音频可能发给 MiMo，重试、语音等请求都可能计费。

示例仅限本机回环地址，其他本机程序也能访问。生产后端需要 HTTPS、身份验证、授权、配额、输入校验、超时和密钥保护。连接断开时取消上游订阅，服务关闭时释放 SDK 客户端。

### 本地测试

用 `dart pub add dev:http` 添加开发依赖。以下独立后端示例使用固定响应，无需真实密钥或网络。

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

## 配置

通过 `MimoClient(config: config)` 传入 `MimoClientConfig` 可设置 `baseUrl`、`headers` 和超时。用 `MimoClient(config: config, httpClient: transport)` 注入 HTTP 客户端。默认情况下 `dispose()` 会关闭传输客户端。调用方法决定实际请求模式，流式使用 `chatStream` 或 `messagesStream`，单次返回使用 `chat` 或 `messages`。

### 从 0.4.0 或 0.8.0 升级

1.0.0 移除了 `OpenAIChatRequest.stream`、`AnthropicMessagesRequest.stream` 和 `MimoClientConfig.httpClient`。请删除流式参数，改为向 `MimoClient` 注入 HTTP 客户端。借用共享客户端时设置 `closeHttpClient: false`，由所有者负责关闭。[迁移指南](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION_ZH.md)提供升级前后的代码对照、手动构造 JSON 的方法以及自 0.4.0 以来的错误处理变化。

### 从 0.3.0 升级

现有对话调用方式可以保留。对于耗时较长的请求，请检查以下设置。

- `connectTimeout` 从发送请求计时，直至收到响应头。`receiveTimeout` 限制响应体连续无数据的时长，也适用于 SSE 和错误响应体。两种超时均抛出 `MimoNetworkException`。
- 取消 SSE 订阅或用 `break` 退出 `await for` 循环即可停止读取底层数据流。
- `maxRetries` 默认为零。启用后，仅在尚未交付输出且收到 HTTP 429、502、503 或 504 时重试。网络故障或已开始输出的流不会自动重放。重复请求可能再次计费。

符合条件的重试会遵循 `Retry-After` 秒数或 HTTP 日期，最多等待 60 秒。超过上限时直接抛出带有 `retryAfter` 的异常。缺失或无效时采用从 100 毫秒到 1600 毫秒的指数退避。`isRetryable` 仅表示 HTTP 状态码符合重试条件。

## 诊断与排错

设置 `MimoClientConfig.onDiagnostic` 可观察请求尝试、状态、重试和超时事件。可记录 `kind`、固定的 `route`、从 1 开始的 `attempt` 以及适用的 `statusCode`、`phase` 或 `delay`。勿记录原始异常、请求头、正文、音频或转写内容。`MimoException` 的可空字段 `requestId` 和 `errorCode` 可用于私下排查，脱敏错误可能省略部分信息。

- **401**（`MimoAuthenticationException`）检查服务端密钥。**400/403**（`MimoApiException`）检查请求参数与模型权限。
- **429**（`MimoRateLimitException`）降低并发并遵循 `retryAfter`。**5xx**（`MimoServerException`）重试前确认服务可用。
- **超时** 根据 `MimoNetworkException.phase` 的 `headers` 或 `body` 调整对应超时设置。
- **缺少文本** 检查候选项是否包含工具调用。遇到 `MimoInvalidResponseException` 应视结果为不可用，避免重放已输出的内容。

## 可选的在线验证

在仓库根目录运行。通过环境变量注入 `MIMO_API_KEY`，并将 `MIMO_BASE_URL` 显式设为可信 HTTPS 源地址。请勿包含 `/v1` 等路径、凭据、查询参数或片段。缺少任一变量时会跳过检查。运行时会实际调用 OpenAI 兼容接口、Anthropic 兼容接口、Responses 的两种模式和语音服务，可能产生费用。语音检查会先合成一段 WAV 音频，再转写这段音频。

```sh
MIMO_BASE_URL=https://api.xiaomimimo.com dart tool/live_check.dart
```

## 环境要求

- Dart SDK >= 3.0.0 且 < 4.0.0
- 仅在线请求需要 Xiaomi MiMo API 密钥，可前往 [platform.xiaomimimo.com](https://platform.xiaomimimo.com/) 获取

CI 在 Dart 3.0.0 和稳定版上运行测试。稳定版任务还会执行静态分析和导入边界检查，并将 `lib/` 的 LCOV 覆盖率报告上传为 GitHub Actions 构件。

## 社区

- [获取帮助](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SUPPORT.md) · [报告缺陷](https://github.com/nervouna/mimo_flutter_sdk_community/issues/new?template=bug_report.yml) · [提出功能建议](https://github.com/nervouna/mimo_flutter_sdk_community/issues/new?template=feature_request.yml)
- [贡献指南](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CONTRIBUTING.md) · [行为准则](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CODE_OF_CONDUCT.md)
- [安全政策](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/SECURITY.md) · [私下报告安全漏洞](https://github.com/nervouna/mimo_flutter_sdk_community/security/advisories/new)

提交公开反馈前，请移除密钥、私密请求内容、录音及转写文本。

## 许可证

[WTFPL](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/LICENSE)
