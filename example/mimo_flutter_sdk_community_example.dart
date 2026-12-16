import 'dart:io';

import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';

import 'src/run.dart';

/// One potentially billable request. Set MIMO_API_KEY on the backend.
Future<void> main() => runExample((client) async {
      stdout.writeln(await client.generateText(
        'Say hello in two words.',
        model: MimoModel.latest.id,
      ));
    });
