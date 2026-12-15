import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('offline consumer uses only the supplied SDK and cleans up on failure',
      () async {
    final root = await Directory.systemTemp.createTemp('mimo_test_');
    addTearDown(() => root.delete(recursive: true));
    final temp = await Directory.fromUri(root.uri.resolve('tmp/')).create();
    final sdk =
        await Directory.fromUri(root.uri.resolve('unpacked sdk/')).create();
    await File('pubspec.yaml').copy('${sdk.path}/pubspec.yaml');
    final files = Directory('lib').listSync(recursive: true).whereType<File>();
    for (final file in files) {
      final copy = File('${sdk.path}/${file.path}');
      await copy.parent.create(recursive: true);
      await file.copy(copy.path);
    }
    // The standalone tool has no access to sibling fixtures or package files.
    await File('tool/check_consumer.dart').copy('${root.path}/check.dart');
    Future<ProcessResult> run() async {
      final result = await Process.run(
        Platform.resolvedExecutable,
        ['check.dart', 'unpacked sdk'],
        workingDirectory: root.path,
        environment: {'TMPDIR': temp.path},
      );
      expect(temp.listSync().where((f) => f.path.contains('mimo_consumer_')),
          isEmpty);
      expect(Directory('${sdk.path}/.dart_tool').existsSync(), isFalse);
      expect(File('${sdk.path}/pubspec.lock').existsSync(), isFalse);
      return result;
    }

    final success = await run();
    expect(success.exitCode, 0, reason: success.stderr.toString());
    expect(success.stdout, 'Offline consumer and web compilation passed.\n');
    expect(success.stderr, isEmpty);

    await File('${sdk.path}/lib/mimo_flutter_sdk_community.dart')
        .writeAsString('library;\n');
    final failure = await run();
    expect(failure.exitCode, isNonZero);
    expect(failure.stdout, isEmpty);
    expect(failure.stderr, 'Consumer check failed during offline fixtures.\n');
  }, skip: Platform.version.startsWith('3.0.'),
      timeout: const Timeout(Duration(minutes: 2)));
}
