# 升级到 MiMo 社区 SDK 1.0.0

[English](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION.md) · **简体中文** · [快速上手](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/README_ZH.md#快速上手)

在 `dependencies` 下设置 `mimo_flutter_sdk_community: ^1.0.0`，运行 `dart pub get`，再运行 `dart analyze` 和项目测试。最低版本仍为 Dart 3.0。

- **从 0.8.0 升级**。检查下文移除的三个选项。如果已通过方法选择流式模式，并直接向客户端注入 HTTP 客户端，保留这些调用即可。两个演示包仍独立于发布的 SDK。
- **从 0.4.0 升级**。完成相同修改后，请继续阅读[错误处理和新增功能](#自-040-以来的变化)。这三个选项在 0.4.0 中可用，在 0.5.0 至 0.8.0 中已标记为弃用。

## 通过方法选择流式模式

删除 `OpenAIChatRequest` 和 `AnthropicMessagesRequest` 的 `stream` 构造参数和字段读取。如果之前通过 `request.stream` 决定调用哪个方法，请将这个选择保存在应用中。从 0.4.0 起，实际发出的流式标志就由 SDK 方法决定。

**升级前（0.4 至 0.8）**。以下片段假设已有配置好的 `MimoClient client` 和字符串 `model`。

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

**升级后（1.0）**。对需要的流各监听一次。如需一次性返回，改用 `await client.chat(chat)` 或 `await client.messages(messages)`。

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

以前直接调用 `toJson()` 会保留传入的标志，默认值为 `false`。现在两种请求每次都返回新的 Map，其中 `stream: false`。仅在手动构造流式 HTTP 请求体时才需要在返回的 Map 上设置标志。`messages.toJson()` 也适用。

```dart
final body = chat.toJson()..['stream'] = true;
```

`ResponsesRequest.toJson()` 仍省略 `stream`。`responses` 和 `responsesStream` 在发送时设置该值。

## 明确谁负责关闭 HTTP 客户端

**升级前（0.4 至 0.8）**。只有未直接传入客户端时才使用 `MimoClientConfig.httpClient`。这里 `transport` 是 `http.Client`，`key` 是服务端密钥字符串，`chat` 是上面的请求。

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

**升级后（1.0），独占客户端**。删除配置中的构造参数及对 `config.httpClient` 的读取，改为直接注入。如果之前两个参数都传了，保留直接传入的那个。默认情况下，`dispose()` 仍只会关闭注入的客户端一次。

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

**升级后（1.0），共享客户端**。设置 `closeHttpClient: false`（自 0.5.0 起可用）。如需在后端直接导入 `package:http`，请运行 `dart pub add http`。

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

全部使用方结束后，所有者调用 `transport.close()`。借用时也要释放 SDK 客户端，释放后不能再发送请求。SDK 自行创建的传输客户端始终由 SDK 关闭。独立的 `OpenAIService` 和 `AnthropicService` 仍接受 `client:`，并在释放时关闭它。

## 自 0.4.0 以来的变化

### 异常、诊断和重试（0.5）

- Chat、Messages 和 Responses 遇到格式错误的 JSON 或 SSE 数据时，请捕获 `MimoInvalidResponseException`。即使 HTTP 状态为 200，服务端错误也可能抛出 `MimoApiException`。请更新原本捕获底层解码异常的逻辑。语音错误会对内容脱敏。
- `MimoRateLimitException.retryAfter` 已上移至 `MimoException`。原有字段读取和限流异常的构造参数仍然可用。基类还提供可空的 `requestId` 和 `errorCode`。超时时检查 `MimoNetworkException.phase`（`headers` 或 `body`）。通过 `MimoClientConfig.onDiagnostic` 观察请求尝试、状态、重试和超时事件。不要记录原始异常、请求头或正文。
- `maxRetries` 仍默认为零。每次重试都可能再次计费。仅在尚未输出时对 HTTP 429、502、503 和 504 重试。`isRetryable` 只判断状态码。网络故障和已部分输出的流不会自动重放。现在优先采用 `Retry-After` 秒数或 HTTP 日期，最多等待 60 秒。超过上限时立即抛出异常。缺失或无效时采用从 100 到 1600 毫秒的指数退避。

### 文本、语音和工具调用片段（0.5）

- 可用 `MimoClient.withApiKey` 配合 `generateText` 或 `streamText` 简化单次提问。两种文本方法默认使用 `mimo-v2.6-flash`。自行管理历史时可用 `response.text` 或 `chatStream(request).textDeltas()`。以上都只取索引 0 的候选项。缺少纯文本时，`text` 为 null，`generateText` 抛出 `MimoInvalidResponseException`，文本流不输出片段。语音合成时，`tts(modelId: ...)` 的非空白字符串优先于枚举。
- 流式工具调用需要按顺序将 `delta.toolCallDeltas` 传给每个候选项各自的 `OpenAIToolCallAccumulator`。旧版 `delta.toolCalls` 跳过缺少字段的调用，保留的 JSON 也可能不完整。正常结束后调用 `finish()`，再用 `call.function.parseArguments()` 解析。JSON 无效或顶层不是对象时抛出 `FormatException`。旧版 `parsedArguments` 解析失败时返回空映射。

### 汇总与会话（0.6）

- `await client.chatStream(request).collect()` 会读取到流结束，保留所有候选项、推理、工具调用、单候选项音频和末尾的用量。未提供用量时保持 null。即使汇总成功，也要检查 `finishReason` 是否为 `length`。如需实时显示，在同一次监听中将所有分块传给 `OpenAIChatAccumulator.add`，正常结束后调用一次 `finish()`。
- 使用 `client.startChat(maxHistoryTurns: 2)` 时只发送新提示词。保留的问答会重发，可能增加费用。`sendMessage` 和 `sendMessageStream` 只有成功完成且候选项 0 包含非空白助手文本、结束原因为 `stop` 时才写入整轮问答。取消、出错或截断时丢弃预览，历史保持不变。保护可能含推理的 `exportHistory()` 数据，恢复时重新设置会话选项并调用 `restoreHistory`。

### JSON 和本地工具（0.7）

- `generateObject<T>` 请求单个 JSON 对象。拒答、截断、带 Markdown 代码围栏或顶层不是对象的回复会在执行 `fromJson` 前抛出 `MimoInvalidResponseException`。请在转换器中校验字段，转换器异常会原样传出。
- 仅向 `generateText` 注册可信的 `MimoTool` 回调来启用本地执行。SDK 先检查整批调用的函数是否已注册、调用 ID 是否唯一以及参数是否为 JSON 对象，再依次执行。应用负责校验完整结构、授权和超时。切勿将模型输出当作代码执行。只返回可发给 MiMo 的数据。
- `maxSteps` 按模型请求计数，包括最终回复，默认 5 次。每次都可能计费。一次运行最多执行 32 个回调。超出预算、回调失败或结果编码失败都会抛出 `MimoToolException`。已发生的副作用无法回滚。

### Flutter 和后端（0.8）

[Flutter 离线演示](https://github.com/nervouna/mimo_flutter_sdk_community/tree/main/demo#中文指南)使用独立的本机回环后端。密钥和工具权限应由可信服务端管理。转发前验证用户身份、检查上传内容并限制用量。在线模式可能将历史记录和媒体发给 MiMo 并产生费用。

## 1.x 的兼容承诺

请导入 `package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart`。该入口发布的所有公开 API 都遵循语义化版本规范，包括 `OpenAIService`、`AnthropicService`、`AnthropicSseData` 和 `JsonExtractor`。修订版本提供兼容性修复，次版本可增加功能，破坏性变更需要升级主版本号。直接导入 `src/` 访问的内部实现不在兼容承诺范围内。

次版本可能增加枚举值，请提供兜底分支或更新穷举式 switch。1.0 保留已有 `MimoModel` 的 ID 和索引。请保存字符串 ID，并在 Chat、Messages 和 Responses 中直接传入。已弃用的 V2 枚举仍提示将 Pro 迁移到 V2.6 Pro，Omni 或 Flash 迁移到 V2.6 Flash，语音合成迁移到 V2.5 TTS。模型可用性、支持的选项和账号权限由服务端独立决定。

参见[任务示例](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/README_ZH.md#按任务选择接口)和[更新日志](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/CHANGELOG.md)。
