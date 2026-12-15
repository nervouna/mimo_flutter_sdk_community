import 'dart:io';

import 'src/run.dart';

/// One potentially billable request. Set MIMO_API_KEY on the backend.
Future<void> main() => runExample((client) async {
      stdout.writeln(await client.generateText('Say hello in two words.'));
    });
