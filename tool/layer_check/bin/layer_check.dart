// Fails (exit 1) when an import or a dependency breaks the layering of internal PLAN §5.3, or a widget
// animates its layout (internal DESIGN §7).
// Usage: dart run tool/layer_check/bin/layer_check.dart [workspace root]
import 'dart:convert';
import 'dart:io';

import 'package:layer_check/layer_check.dart';

final _directive = RegExp(r'''^\s*(?:import|export)\s+((?:'[^']*'|"[^"]*"|[^;'"])*);''',
    multiLine: true);
final _stringLiteral = RegExp(r''''([^']*)'|"([^"]*)"''');

void main(List<String> args) {
  final root = Directory(args.isEmpty ? Directory.current.path : args.first).absolute;
  final problems = <String>[];
  var files = 0;

  for (final dir in ['packages', 'app/lib']) {
    final base = Directory('${root.path}/$dir');
    if (!base.existsSync()) continue;
    for (final entity in base.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final rel = entity.path.substring(root.path.length + 1);
      if (rel.contains('/.dart_tool/') || rel.contains('/build/')) continue;
      files++;
      final source = entity.readAsStringSync();
      int lineOf(int offset) => '\n'.allMatches(source.substring(0, offset)).length + 1;
      for (final motion in checkMotion(rel, source)) {
        problems.add('$rel:${lineOf(motion.offset)}: ${motion.name} — lays out at each frame (internal DESIGN §7)');
      }
      for (final match in _directive.allMatches(source)) {
        final line = lineOf(match.start);
        for (final literal in _stringLiteral.allMatches(match.group(1)!)) {
          final uri = literal.group(1) ?? literal.group(2)!;
          final reason = checkImport(rel, uri);
          if (reason != null) problems.add('$rel:$line: $uri — $reason');
        }
      }
    }
  }

  final graphFile = File('${root.path}/.dart_tool/package_graph.json');
  if (graphFile.existsSync()) {
    final graph = jsonDecode(graphFile.readAsStringSync()) as Map<String, Object?>;
    problems.addAll(checkPackageGraph(graph).map((p) => 'pubspec: $p'));
  } else {
    problems.add('missing .dart_tool/package_graph.json: run `flutter pub get` first');
  }

  if (problems.isEmpty) {
    stdout.writeln('layer_check: OK ($files files)');
  } else {
    problems.forEach(stderr.writeln);
    stderr.writeln('layer_check: ${problems.length} violation(s)');
    exitCode = 1;
  }
}
