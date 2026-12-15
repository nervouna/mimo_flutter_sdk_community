import 'dart:async';
import 'dart:io';

import 'package:mimo_demo_backend/backend.dart';

Future<void> main(List<String> args) async {
  int? port;
  var live = false;
  for (final arg in args) {
    if (arg == '--live' && !live) {
      live = true;
    } else if (port == null &&
        RegExp(r'^--port=[0-9]{1,5}$').hasMatch(arg) &&
        int.parse(arg.substring(7)) <= 65535) {
      port = int.parse(arg.substring(7));
    } else {
      stderr.writeln(
          'Usage: dart run bin/server.dart [--port=0..65535] [--live]');
      exitCode = 64;
      return;
    }
  }

  final Backend backend;
  try {
    backend = await Backend.start(
      port: port ?? 8787,
      live: live,
      apiKey: Platform.environment['MIMO_API_KEY'],
    );
  } on ArgumentError {
    stderr.writeln('Live mode requires MIMO_API_KEY.');
    exitCode = 64;
    return;
  } on SocketException {
    stderr.writeln('Cannot bind the loopback server.');
    exitCode = 1;
    return;
  }

  final stop = Completer<void>();
  void shutdown(ProcessSignal signal) {
    if (!stop.isCompleted) stop.complete();
  }

  final signals = [
    ProcessSignal.sigint.watch().listen(shutdown),
    if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(shutdown),
  ];
  stdout.writeln(backend.url);
  await stop.future;
  for (final subscription in signals) {
    await subscription.cancel();
  }
  await backend.close();
}
