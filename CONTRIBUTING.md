# Contributing · 参与贡献

This community SDK is written in pure Dart. English and Chinese contributions are welcome. Read the [code of conduct](CODE_OF_CONDUCT.md). For questions or private reports, see [support](SUPPORT.md).

这是一个纯 Dart 社区 SDK，欢迎用中文或英文参与。请先阅读[行为准则](CODE_OF_CONDUCT.md)。提问或私密报告请看[支持指南](SUPPORT.md)。

## Local checks · 本地检查

Install [stable Dart](https://dart.dev/get-dart), fork this repository, clone your fork and create a branch from the latest upstream `main`. Run these commands at the repository root. Dependency installation and the packaging dry run may need network access. No API key is needed.

安装 [Dart 稳定版](https://dart.dev/get-dart)，在 GitHub 上 fork 本仓库，克隆自己的副本，从上游最新的 `main` 创建分支。在仓库根目录运行以下命令。安装依赖和发布预检可能需要联网，全程无需 API 密钥。

```sh
dart pub get
dart analyze --fatal-infos
dart tool/check_imports.dart
dart test -r expanded
dart tool/check_consumer.dart
dart pub publish --dry-run
```

The consumer check uses the cache populated by `dart pub get`. It creates a temporary package, runs `dart pub get --offline`, exercises the public API with mock HTTP responses and compiles a web entry point with `dart compile js`. To check an unpacked SDK instead, run `dart tool/check_consumer.dart ./unpacked-sdk` with the directory containing its `pubspec.yaml`. The dry run checks packaging without uploading anything.

使用方检查会利用 `dart pub get` 填充的缓存，在临时项目中运行 `dart pub get --offline`，用模拟 HTTP 响应测试公开 API，再用 `dart compile js` 编译 Web 入口。要检查已解压的 SDK，请运行 `dart tool/check_consumer.dart ./unpacked-sdk`，指定包含其 `pubspec.yaml` 的目录。发布预检只检查打包结果，不会上传文件。

**Optional paid checks.** Only run `dart tool/live_check.dart` if you intend to send synthetic requests and incur potential charges. Set `MIMO_API_KEY` and a trusted HTTPS origin in `MIMO_BASE_URL` privately in your local environment. Never share their values. Offline tests are sufficient for a contribution.

**可选的付费检查。** 只有在愿意发送模拟内容并承担可能的费用时，才运行 `dart tool/live_check.dart`。在本地环境私下配置 `MIMO_API_KEY` 和可信的 HTTPS 服务源地址 `MIMO_BASE_URL`，不要公开变量值。投稿只需离线测试。

## Pull requests · 提交改动

1. Discuss large API changes in an [issue](https://github.com/nervouna/mimo_flutter_sdk_community/issues/new/choose) first. Keep each PR focused on one change. 大幅调整 API 前请先建单讨论，每个 PR 聚焦一项改动。
2. Add a failing test for a bug, then fix it. Use synthetic fixtures. For user-visible changes update [CHANGELOG.md](CHANGELOG.md), both READMEs and the example as applicable. 修复缺陷前先用模拟数据写出能复现问题的测试。用户可见的改动请更新变更日志，按需同步中英文说明及示例。
3. Push to your fork and open a PR against upstream `main`. Link the issue, summarize results and explain skipped checks. Leave the delivery record to maintainers. 将分支推送到自己的 fork，向上游 `main` 提交 PR，关联问题，简述检查结果及跳过原因。交付记录由维护者填写。
4. Reviewers check API compatibility, test coverage, privacy and CI results on stable Dart and the minimum SDK. Address feedback on the same branch. 审核会检查 API 兼容性、测试覆盖、隐私，以及稳定版和最低版本 Dart 的 CI 结果。请在原分支回应反馈。

Keep credentials, private payloads, audio and transcripts out of commits, reports and logs. 提交、报告和日志中不得包含凭据、私密请求或响应、音频及转写文本。
