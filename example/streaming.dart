import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main([List<String> args = const []]) => runExample((client) async {
      const prompt = 'Count from one to five.';
      if (args.contains('--collect')) {
        final request = OpenAIChatRequest(
          model: MimoModel.mimoV26Flash.id,
          messages: [OpenAIMessage.user(prompt)],
        );
        // Consume once through the final usage event, if present.
        final response = await client.chatStream(request).collect();
        stdout.writeln(response.text);
        stdout.writeln('Tokens: ${response.usage?.totalTokens}');
        return;
      }

      await for (final part in client.streamText(prompt)) {
        stdout.write(part);
      }
      stdout.writeln();
    });
