# MiMo Chat · Flutter web demo

[简体中文](#中文指南) · [Flutter UI](flutter_chat/README.md) · [Backend HTTP contract](backend/README.md)

Try streaming chat, image attachments and speech in Chrome without a MiMo
account. The Flutter app sends requests only to the Dart backend at
`http://127.0.0.1:8787`. Only the backend uses the SDK and only in live mode.
The published Dart package excludes both demos.

## Run offline

Use stable Flutter with web support and Chrome. Put Flutter’s `bin` on your
PATH for both `flutter` and the bundled `dart`. No separate Dart installation
is needed. Allow network access for the initial tool and package downloads.

Clone the repository once with
`git clone https://github.com/nervouna/mimo_flutter_sdk_community.git`.
Open two terminals in the resulting `mimo_flutter_sdk_community` directory.

**Terminal 1** — Start the backend and leave it running. Wait for
`http://127.0.0.1:8787` to appear.

```sh
cd demo/backend
dart pub get
dart run bin/server.dart
```

**Terminal 2** — Serve the web app with bundled resources.

```sh
cd demo/flutter_chat
flutter pub get
flutter run -d web-server --release --web-hostname=127.0.0.1 --web-port=7357 --no-web-resources-cdn
```

Open <http://127.0.0.1:7357> in Chrome. Check for **Offline demo**, the
default even when a key is present. If you see **Disconnected**, check
terminal 1 and click the badge to refresh. Keep the ports above for manual
use. Press Ctrl+C in both terminals when finished.

1. Send a prompt and watch the sample reply arrive in parts. Try **Stop**
   and **Retry**. Each message can contain up to 4,096 UTF-16 code units.
2. Attach one PNG or JPEG up to 1 MiB and send a question. The offline
   reply identifies the format. Only the current turn sends image bytes.
3. Select **Record voice** and allow microphone access. Stopping sends the
   recording for transcription immediately, automatically after 60 seconds.
   The app records mono 16 kHz PCM WAV. You can also upload WAV or MP3 up
   to 5 MiB. Edit the sample transcript before sending it as a message.
4. Select **Play demo chime** on a reply of up to 1,000 UTF-16 code units.
   Offline speech returns a two-note WAV chime.

## History and optional live requests

The UI keeps up to ten completed exchanges in memory and resends their
text with each new prompt. Incomplete turns stay out of history. Reload
or choose **New conversation** to clear it. The backend stores no chat
history.

Clear the conversation before switching modes. To opt in, stop the backend,
set a nonblank `MIMO_API_KEY` only in the backend process environment and
run `dart run bin/server.dart --live` from `demo/backend` after the setup
above. Refresh the badge and confirm **Live · Billable**. To return offline,
restart without `--live` and refresh again.

MiMo can receive prompts, prior text, images, recordings and text for
playback. Requests, including retries, transcription and speech synthesis,
may cost money. Stopping a request may still incur charges. Only send
material you can share and review the provider’s retention terms first.
Keep keys out of Flutter builds, URLs and browser requests.

Keep both servers on loopback. Other local programs can call the backend.
For production, use HTTPS, authentication, authorization, quotas, rate
limits, timeouts, media validation, secret management and redacted logs.

## 中文指南

在 Chrome 中体验流式对话、图片和语音，无需 MiMo 账号。Flutter 界面只访问
`http://127.0.0.1:8787` 上的 Dart 后端。只有后端在在线模式下调用 SDK。
pub.dev 发布包不含这两个示例。

### 离线启动

准备支持 Web 的稳定版 Flutter 和 Chrome。将 Flutter 的 `bin` 加入 PATH，
即可使用 `flutter` 和自带的 `dart`，无需另装 Dart。首次下载工具和依赖需要联网。

执行一次 `git clone https://github.com/nervouna/mimo_flutter_sdk_community.git`，
然后在克隆得到的 `mimo_flutter_sdk_community` 根目录打开两个终端。

**终端 1** 启动后端，看到 `http://127.0.0.1:8787` 后保持运行。

```sh
cd demo/backend
dart pub get
dart run bin/server.dart
```

**终端 2** 启动使用本地资源的网页。

```sh
cd demo/flutter_chat
flutter pub get
flutter run -d web-server --release --web-hostname=127.0.0.1 --web-port=7357 --no-web-resources-cdn
```

用 Chrome 打开 <http://127.0.0.1:7357>，确认显示 **Offline demo**。
即使环境中已有密钥，后端默认仍离线运行。若显示 **Disconnected**，检查终端 1
后点击状态标记刷新。手动运行时请保留上述端口。结束时在两个终端分别按 Ctrl+C。

1. 发送提示词，观察分段出现的示例回复。可用 **Stop** 停止、**Retry** 重试。
   每条消息最多 4,096 个 UTF-16 代码单元。
2. 附上单张不超过 1 MiB 的 PNG 或 JPEG 并提问。离线回复会指出图片格式。
   仅本轮发送图片数据。
3. 选择 **Record voice** 并允许使用麦克风。录音最长 60 秒，停止后立即提交转写。
   录音格式为单声道 16 kHz PCM WAV，也可上传不超过 5 MiB 的 WAV 或 MP3。
   可编辑示例转写内容后再作为消息发送。
4. 对不超过 1,000 个 UTF-16 代码单元的回复选择 **Play demo chime**，
   离线模式会播放包含两个音符的 WAV 提示音。

### 历史记录与可选在线模式

界面在内存中保留最近十轮完整问答，每次提问都会重发这些文本。未完成的轮次不会
进入历史。刷新页面或选择 **New conversation** 可清空记录。后端不保存对话历史。

切换模式前请先清空对话。完成上述设置后，如需在线体验，停止后端，仅在后端进程
环境中设置非空白的 `MIMO_API_KEY`，在 `demo/backend` 运行
`dart run bin/server.dart --live`。点击状态标记刷新，确认显示 **Live · Billable**。
去掉 `--live` 重启并刷新即可恢复离线模式。

提示词、历史文本、图片、录音和待朗读文本可能发给 MiMo。请求可能计费，包括重试、
转写和语音合成，停止请求也可能产生费用。请先了解服务商的数据保留条款，仅发送
允许分享的内容。切勿将密钥放入 Flutter 构建产物、网址或浏览器请求。

两个服务仅限本机回环地址。其他本机程序也能调用后端。生产环境需要 HTTPS、
身份验证、授权、配额、限流、超时、媒体验证、密钥管理和日志脱敏。

## Offline checks · 离线检查

Run these commands in order from the repository root. Resolve backend
dependencies **before** running the Flutter suite, even for a fresh checkout
with Flutter packages already installed. The integration test starts its
own offline backend on a free loopback port and stops it after the test.
No running server, browser or key is needed.

从仓库根目录依次执行以下命令。即使已安装 Flutter 依赖，也要在运行 Flutter
测试前先获取后端依赖。集成测试会在空闲的回环端口启动离线后端，结束后自动关闭。
无需预先启动服务、打开浏览器或配置密钥。

```sh
cd demo/backend
dart pub get
dart analyze --fatal-infos
dart test -r expanded
cd ../flutter_chat
flutter pub get
flutter analyze --fatal-infos
flutter test --reporter expanded
flutter build web --release --no-web-resources-cdn
```
