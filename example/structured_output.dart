import 'dart:convert';
import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main() => runExample((client) async {
      final response = await client.chat(
        OpenAIChatRequest(
          model: MimoModel.mimoV26Pro.id,
          messages: [
            OpenAIMessage.user(
              '列出 3 种编程语言。返回 JSON: '
              '{"languages": [{"name": "...", "year": 1990}]}',
            ),
          ],
          responseFormat: const OpenAIResponseFormat.jsonObject(),
          maxCompletionTokens: 256,
        ),
      );
      final data = jsonDecode(response.text!) as Map<String, dynamic>;
      stdout.writeln(data['languages']);
    });
