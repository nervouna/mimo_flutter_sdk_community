import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main() => runExample((client) async {
      final response = await client.chat(
        OpenAIChatRequest(
          model: MimoModel.mimoV26Pro.id,
          messages: [
            OpenAIMessage.system('你是一个简洁的助手。'),
            OpenAIMessage.user('用一句话介绍自己'),
          ],
          temperature: 0.7,
          maxCompletionTokens: 256,
        ),
      );
      stdout.writeln(response.text);
      stdout.writeln('Tokens: ${response.usage?.totalTokens}');
    });
