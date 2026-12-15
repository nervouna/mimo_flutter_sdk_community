import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

/// With a key, this backend example makes two potentially billable requests.
Future<void> main() async {
  final key = Platform.environment['MIMO_API_KEY']?.trim();
  if (key == null || key.isEmpty) {
    stdout.writeln('SKIP: MIMO_API_KEY is missing.');
    return;
  }

  final client = MimoClient(config: MimoClientConfig(apiKey: key));
  try {
    final request = ResponsesRequest(
      model: MimoModel.mimoV26Flash.id,
      input: 'Say hello in two words.',
      reasoningEffort: 'none',
      maxOutputTokens: 32,
    );
    final result = await client.responses(request);
    stdout.writeln(result.outputText);

    await for (final event in client.responsesStream(request)) {
      final delta = event.delta;
      if (event.type == 'response.output_text.delta' && delta != null) {
        stdout.write(delta);
      }
    }
    stdout.writeln();
  } catch (_) {
    exitCode = 1;
  } finally {
    client.dispose();
  }
}
