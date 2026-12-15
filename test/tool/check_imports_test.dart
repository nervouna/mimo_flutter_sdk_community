import 'dart:io';

import 'package:test/test.dart';

void main() {
  late Directory project;

  setUp(() async {
    project = await Directory.systemTemp.createTemp('mimo_imports_');
    addTearDown(() => project.delete(recursive: true));
  });

  Future<ProcessResult> check(String source) async {
    final file = File.fromUri(
        project.uri.resolve('lib/src/models/openai/nested/message.dart'));
    await file.create(recursive: true);
    await file.writeAsString(source);
    return Process.run(
      Platform.resolvedExecutable,
      [
        '--packages=${File('.dart_tool/package_config.json').absolute.path}',
        File('tool/check_imports.dart').absolute.path,
      ],
      workingDirectory: project.path,
    );
  }

  test('nested relative and package imports report equivalent violations',
      () async {
    final result = await check("""
import '../../../errors/mimo_exception.dart';
import "package:mimo_flutter_sdk_community/src/errors/mimo_exception.dart";
import
  './../../../utils/../errors/mimo_exception.dart'
  as errors;
import '../allowed.dart'
  if (dart.library.io) "../../../services/openai_service.dart";
""");
    expect(result.exitCode, 4, reason: result.stderr.toString());
    const prefix = 'VIOLATION: models/openai/nested/message.dart imports ';
    expect(result.stderr.toString().split('\n').take(4), [
      ...List.filled(3, '${prefix}errors/ (denied for models/)'),
      '${prefix}services/ (denied for models/)',
    ]);
  });

  test(
      'utility, same-module and external imports are allowed, fake directives ignored',
      () async {
    final result = await check("""
import 'dart:async';
import '../../../utils/json_extractor.dart';
import "package:mimo_flutter_sdk_community/src/utils/json_extractor.dart";
import '../allowed.dart';
import 'package:another/src/errors/example.dart';
// import 'package:mimo_flutter_sdk_community/src/errors/example.dart';
/* import '../../../services/example.dart'; */
const sample = "import 'package:mimo_flutter_sdk_community/src/errors/example.dart';";
""");
    expect(result.exitCode, 0, reason: result.stderr.toString());
    expect(result.stdout, contains('0 violations'));
  });
}
