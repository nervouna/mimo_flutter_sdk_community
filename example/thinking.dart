import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main() => runExample((client) async {
      final response = await client.chat(
        OpenAIChatRequest(
          model: MimoModel.mimoV26Pro.id,
          messages: [OpenAIMessage.user('25 * 47 等于多少？请逐步推理。')],
          thinking: const OpenAIThinkingConfig.enabled(),
          maxCompletionTokens: 1024,
        ),
      );
      stdout.writeln(response.text);
    });
