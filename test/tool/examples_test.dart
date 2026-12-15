import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mimo_flutter_sdk_community/mimo_flutter_sdk_community.dart';
import 'package:test/test.dart';

import '../../example/local_tool.dart' as local;
import '../../example/typed_object.dart' as typed;

void main() {
  group('offline example replies', () {
    late MimoClient client;
    final requests = <Map<String, dynamic>>[];
    final replies = <Map<String, dynamic>>[];

    setUp(() {
      requests.clear();
      replies.clear();
      client = MimoClient(
        config: const MimoClientConfig(apiKey: 'offline'),
        httpClient: MockClient((request) async {
          requests.add(jsonDecode(utf8.decode(request.bodyBytes)));
          final message = replies.removeAt(0);
          return http.Response(
            jsonEncode({
              'id': 'test',
              'object': 'chat.completion',
              'created': 0,
              'model': 'mock',
              'choices': [
                {
                  'index': 0,
                  'finish_reason':
                      message.containsKey('tool_calls') ? 'tool_calls' : 'stop',
                  'message': {'role': 'assistant', ...message},
                },
              ],
            }),
            200,
          );
        }),
      );
    });
    tearDown(() => client.dispose());

    test('maps a typed city and rejects blank names', () async {
      replies.addAll([
        {'content': '{"city":"Tokyo"}'},
        {'content': '{"city":"  "}'},
      ]);
      expect((await typed.capital(client)).name, 'Tokyo');
      expect(requests.single['response_format'], {'type': 'json_object'});
      await expectLater(typed.capital(client), throwsFormatException);
    });

    Map<String, dynamic> weatherCall(String arguments) => {
          'reasoning_content': 'private',
          'tool_calls': [
            {
              'type': 'function',
              'id': 'weather',
              'function': {'name': 'get_weather', 'arguments': arguments},
            },
          ],
        };

    test('returns final text after replaying the call and local result',
        () async {
      final call = weatherCall('{"city":"Beijing"}');
      replies.addAll([call, {'content': 'It is 21 C.'}]);
      expect(await local.weatherReport(client), 'It is 21 C.');
      expect(requests, hasLength(2));
      expect(requests.last['messages'], [
        ...requests.first['messages'] as List,
        {'role': 'assistant', ...call},
        {'role': 'tool', 'tool_call_id': 'weather', 'content': '{"celsius":21}'},
      ]);
    });

    test('invalid local arguments stop before follow-up without leaking data',
        () async {
      replies.add(weatherCall('{"city":"private"}'));
      await expectLater(
        local.weatherReport(client),
        throwsA(isA<MimoToolException>()
            .having((e) => e.toString(), 'error', isNot(contains('private')))),
      );
      expect(requests, hasLength(1));
    });
  });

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
          'local_tool.dart',
          'typed_object.dart',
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
