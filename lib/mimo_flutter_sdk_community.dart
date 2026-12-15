/// Unofficial Dart SDK for Xiaomi MiMo.
///
/// Import `package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart`.
/// The 1.x compatibility policy covers the public exports of this library,
/// including [OpenAIService], [AnthropicService], [AnthropicSseData] and
/// [JsonExtractor]. Breaking changes require a major release. Direct `src/`
/// imports are internal. Allow for new enum values in switches and store
/// [MimoModel.id] strings. Model availability and capabilities depend on the
/// provider and account.
///
/// On a trusted backend, pass a server-side key to [MimoClient.withApiKey].
/// Keep credentials out of Flutter builds. This example skips a missing or
/// blank key and otherwise makes one potentially billable request.
///
/// ```dart
/// import 'dart:io';
///
/// import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
///
/// Future<void> main() async {
///   final key = Platform.environment['MIMO_API_KEY']?.trim();
///   if (key == null || key.isEmpty) {
///     stdout.writeln('SKIP: MIMO_API_KEY is missing.');
///     return;
///   }
///
///   final client = MimoClient.withApiKey(key);
///   try {
///     stdout.writeln(await client.generateText('Say hello in two words.'));
///   } on MimoException catch (error) {
///     stderr.writeln('MiMo request failed (HTTP ${error.statusCode ?? "unknown"}).');
///     exitCode = 1;
///   } catch (_) {
///     stderr.writeln('Example failed. Check the input and response format.');
///     exitCode = 1;
///   } finally {
///     client.dispose();
///   }
/// }
/// ```
///
/// Use [MimoClient.chatStream] for choice and tool deltas, [MimoClient.messages]
/// for Anthropic content blocks or [MimoClient.responses] for Responses items.
/// See the [1.0 migration guide](https://github.com/nervouna/mimo_flutter_sdk_community/blob/main/MIGRATION.md).
library;

// Client
export 'src/client/client_config.dart';
export 'src/client/mimo_client.dart' show ChatSession, MimoClient, MimoTool;

// Common enums
export 'src/models/common.dart';

// OpenAI models
export 'src/models/openai/openai_chunk.dart';
export 'src/models/openai/openai_content.dart';
export 'src/models/openai/openai_request.dart';
export 'src/models/openai/openai_response.dart';
export 'src/models/openai/openai_tool.dart';
export 'src/models/openai/responses.dart';

// Anthropic models
export 'src/models/anthropic/anthropic_chunk.dart';
export 'src/models/anthropic/anthropic_content.dart';
export 'src/models/anthropic/anthropic_request.dart';
export 'src/models/anthropic/anthropic_response.dart';
export 'src/models/anthropic/anthropic_tool.dart';

// Errors
export 'src/errors/mimo_exception.dart';

// Utils
export 'src/utils/json_extractor.dart';

// Transport
export 'src/transport/anthropic_sse_data.dart';

// Services (advanced usage)
export 'src/services/openai_service.dart';
export 'src/services/anthropic_service.dart';
