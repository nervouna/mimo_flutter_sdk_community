import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main() => runExample((client) async {
      final response = await client.chat(
        OpenAIChatRequest(
          model: MimoModel.mimoV26Pro.id,
          messages: [OpenAIMessage.user('今天有什么重要新闻？')],
          tools: [OpenAITool.webSearch()],
          maxCompletionTokens: 512,
        ),
      );
      stdout.writeln(response.text);
    });
