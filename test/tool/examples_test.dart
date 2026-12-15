import 'dart:io';

import 'package:test/test.dart';

void main() {
  final examples = Directory('example')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('both guides link every runnable example', () {
    final names = examples.map((file) => file.uri.pathSegments.last);
    expect(
        names,
        containsAll([
          'mimo_flutter_sdk_community_example.dart',
          'chat.dart',
          'streaming.dart',
          'conversation.dart',
          'vision.dart',
          'tools.dart',
          'thinking.dart',
          'structured_output.dart',
          'anthropic.dart',
          'search.dart',
          'speech.dart',
          'responses.dart',
        ]));
    for (final guide in ['README.md', 'README_ZH.md']) {
      final markdown = File(guide).readAsStringSync();
      for (final name in names) {
        expect(
            markdown,
            contains('](https://github.com/nervouna/'
                'mimo_flutter_sdk_community/blob/main/example/$name)'),
            reason: '$guide should link $name');
      }
    }
  });

  for (final blank in [false, true]) {
    test('examples skip offline with a ${blank ? "blank" : "missing"} key',
        () async {
      final temp = await Directory.systemTemp.createTemp('mimo_examples_');
      addTearDown(() => temp.delete(recursive: true));
      final cwd = await Directory('${temp.path}/work').create();
      // Compile once per environment and intercept SDK HTTP use before I/O.
      final runner = File('${temp.path}/run.dart');
      final source = StringBuffer("import 'dart:io';\n");
      for (var i = 0; i < examples.length; i++) {
        source.writeln("import '${examples[i].absolute.uri}' as e$i;");
      }
      source
          .writeln('Future<void> main() => HttpOverrides.runZoned(() async {');
      for (var i = 0; i < examples.length; i++) {
        source.writeln('  await e$i.main();');
      }
      source.writeln('''
}, createHttpClient: (_) {
  stderr.writeln('Unexpected HTTP client');
  throw StateError('Offline only');
});
''');
      await runner.writeAsString(source.toString());
      final result = await Process.run(
        Platform.resolvedExecutable,
        [
          '--packages=${File('.dart_tool/package_config.json').absolute.path}',
          runner.path
        ],
        workingDirectory: cwd.path,
        includeParentEnvironment: false,
        environment: {if (blank) 'MIMO_API_KEY': '  \t'},
      );
      expect(result.stderr, isEmpty);
      expect(result.exitCode, 0);
      expect(
          result.stdout, 'SKIP: MIMO_API_KEY is missing.\n' * examples.length);
      expect(cwd.listSync(), isEmpty);
    });
  }
}
