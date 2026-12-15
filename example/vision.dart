import 'dart:convert';
import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main([List<String> args = const []]) => runExample((client) async {
      if (args.length != 1) {
        stdout.writeln('SKIP: Pass a local PNG file to upload.');
        return;
      }
      final png = await File(args.single).readAsBytes();
      final response = await client.chat(OpenAIChatRequest(
        model: MimoModel.mimoV26Flash.id,
        messages: [
          OpenAIMessage.userContent([
            OpenAIMessageContent.text('Describe this image.'),
            OpenAIMessageContent.imageBase64(base64Encode(png), 'image/png'),
          ]),
        ],
        maxCompletionTokens: 256,
      ));
      stdout.writeln(response.text);
    });
