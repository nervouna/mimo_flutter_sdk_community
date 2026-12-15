import 'dart:io';

import 'src/run.dart';

Future<void> main() => runExample((client) async {
      await for (final part in client.streamText('Count from one to five.')) {
        stdout.write(part);
      }
      stdout.writeln();
    });
