import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

Future<void> main([List<String> args = const []]) => runExample((client) async {
      final request = ResponsesRequest(
        model: MimoModel.mimoV26Flash.id,
        input: 'Say hello in two words.',
        reasoningEffort: 'none',
        maxOutputTokens: 32,
      );
      if (args.contains('--stream')) {
        await for (final event in client.responsesStream(request)) {
          if (event.type == 'response.output_text.delta') {
            stdout.write(event.delta ?? '');
          }
        }
        stdout.writeln();
      } else {
        final result = await client.responses(request);
        stdout.writeln(result.outputText);
      }
    });
