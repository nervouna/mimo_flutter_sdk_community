import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:mimo_chat/gateway.dart';
import 'package:mimo_chat/media.dart';

// Keep the gateway's loopback contract while targeting this test's server.
class _PortClient extends http.BaseClient {
  _PortClient(this.port);

  final int port;
  final _client = IOClient(HttpClient()..findProxy = (_) => 'DIRECT');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest input) {
    final request = input as http.AbortableRequest;
    expect(request.url.origin, 'http://127.0.0.1:8787');
    final local = http.AbortableRequest(
      request.method,
      request.url.replace(port: port),
      abortTrigger: request.abortTrigger,
    )
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects
      ..persistentConnection = request.persistentConnection
      ..headers.addAll(request.headers)
      ..bodyBytes = request.bodyBytes;
    return _client.send(local);
  }

  @override
  void close() => _client.close();
}

void main() {
  test('offline gateway streams chat and handles images and speech', () async {
    final server = await Process.start(
      'dart',
      ['bin/server.dart', '--port=0'],
      workingDirectory: '../backend',
      includeParentEnvironment: false,
      environment: Map.of(Platform.environment)
        ..remove('MIMO_API_KEY')
        ..remove('MIMO_BASE_URL'),
    );
    final errors = server.stderr.drain<void>();
    addTearDown(() async {
      server.kill();
      await server.exitCode.timeout(const Duration(seconds: 3), onTimeout: () {
        server.kill(ProcessSignal.sigkill);
        return server.exitCode;
      });
      await errors;
    });

    const timeout = Duration(seconds: 10);
    await server.stdin.close();
    final lines = await server.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .take(1)
        .toList()
        .timeout(timeout);
    expect(
      lines,
      isNotEmpty,
      reason: 'Backend did not start. Run dart pub get in demo/backend first.',
    );
    final line = lines.single;
    expect(line, matches(r'^http://127\.0\.0\.1:[1-9][0-9]*$'));
    final port = Uri.parse(line).port;
    Gateway gateway() {
      final client = Gateway(_PortClient(port));
      addTearDown(client.close);
      return client;
    }

    expect(await gateway().health().timeout(timeout), Mode.offline);
    final parts = await gateway()
        .chat([], 'Hello', null)
        .toList()
        .timeout(timeout);
    expect(parts, [
      'Offline demo · ',
      'Hello! ',
      'This reply was generated locally.',
    ]);

    final image = MediaFile(
      'image/png',
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
        '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    final reply = await gateway()
        .chat([Turn('Hello', parts.join())], 'Describe this', image)
        .join()
        .timeout(timeout);
    expect(reply, contains('Received a PNG image.'));

    final wav = await gateway().speech(reply).timeout(timeout);
    expect(wav.length, greaterThan(44));
    expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
    final transcript = await gateway()
        .transcribe(MediaFile('audio/wav', wav))
        .timeout(timeout);
    expect(transcript, 'Offline demo · Hello from the recording.');
  });
}
