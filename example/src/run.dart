import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

/// Only run on a trusted backend. Requests may incur charges.
Future<void> runExample(Future<void> Function(MimoClient) action) async {
  final key = Platform.environment['MIMO_API_KEY']?.trim();
  if (key == null || key.isEmpty) {
    stdout.writeln('SKIP: MIMO_API_KEY is missing.');
    return;
  }

  final client = MimoClient.withApiKey(key);
  try {
    await action(client);
  } on MimoException catch (error) {
    stderr.writeln(
        'MiMo request failed (HTTP ${error.statusCode ?? "unknown"}).');
    exitCode = 1;
  } catch (_) {
    stderr.writeln('Example failed. Check the input and response format.');
    exitCode = 1;
  } finally {
    client.dispose();
  }
}
