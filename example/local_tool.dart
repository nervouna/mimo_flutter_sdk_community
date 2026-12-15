import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';
import 'src/weather.dart';

Future<void> main() => runExample((client) async {
      stdout.writeln(await weatherReport(client));
    });

Future<String> weatherReport(MimoClient client) => client.generateText(
      'Call get_weather once with city "Beijing", then report the sample '
      'temperature in one sentence.',
      tools: [
        MimoTool(
          name: 'get_weather',
          description: 'Return a fixed sample temperature for Beijing only.',
          parameters: weatherSchema,
          execute: (args) {
            // The SDK checks the argument object. Enforce local policy here.
            if (args.length != 1 || args['city'] != 'Beijing') {
              throw const FormatException('Unsupported weather query.');
            }
            return {'celsius': 21};
          },
        ),
      ],
      // Each model request may be billed. Reserve one for the final reply.
      maxSteps: 2,
      maxCompletionTokens: 256,
    );
