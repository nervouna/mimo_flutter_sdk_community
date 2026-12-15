// ignore_for_file: avoid_print

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

/// Denied cross-module imports.
/// Key = source module, Value = set of modules it must NOT import.
const _denied = {
  'errors': {'client', 'services', 'models', 'transport', 'utils'},
  'transport': {'client', 'services', 'models', 'utils', 'errors'},
  'utils': {'client', 'services', 'models', 'transport'},
  'models': {'client', 'services', 'transport', 'errors'},
};

const _package = 'mimo_flutter_sdk_community';

Iterable<String> _imports(File file) sync* {
  final unit = parseString(content: file.readAsStringSync()).unit;
  for (final directive in unit.directives.whereType<ImportDirective>()) {
    for (final uri in [
      directive.uri,
      for (final configuration in directive.configurations) configuration.uri,
    ]) {
      final value = uri.stringValue;
      if (value != null) yield value;
    }
  }
}

void main() {
  final srcDir = Directory('lib/src');
  final root = srcDir.absolute.uri;
  var violations = 0;

  for (final file in srcDir.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;

    final source = file.absolute.uri;
    final relative = source.path.substring(root.path.length);
    final module = relative.split('/').first;

    final denied = _denied[module];
    if (denied == null || denied.isEmpty) continue;

    for (final value in _imports(file)) {
      final uri = Uri.parse(value);
      final Uri target;
      if (uri.scheme == 'package') {
        final segments = uri.pathSegments;
        if (segments.isEmpty || segments.first != _package) continue;
        target =
            root.resolve('../').resolveUri(Uri(pathSegments: segments.skip(1)));
      } else if (!uri.hasScheme) {
        target = source.resolveUri(uri);
      } else {
        continue;
      }
      if (!target.path.startsWith(root.path)) continue;
      final targetModule = target.pathSegments[root.pathSegments.length - 1];
      if (denied.contains(targetModule)) {
        violations++;
        stderr.writeln(
          'VIOLATION: $relative imports $targetModule/ (denied for $module/)',
        );
      }
    }
  }

  if (violations > 0) {
    stderr.writeln('\n$violations architecture violation(s) found.');
    exit(violations > 255 ? 255 : violations);
  }

  print('Architecture check passed. 0 violations.');
}
