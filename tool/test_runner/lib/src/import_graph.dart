import 'dart:io';

final _directive = RegExp(
  r'''^\s*(?:import|export|part(?!\s+of\b))\s+((?:'[^']*'|"[^"]*"|[^;'"])*);''',
  multiLine: true,
);
final _literal = RegExp(r''''([^']*)'|"([^"]*)"''');

/// The URIs a Dart source imports, exports or has as parts: every branch of a conditional import.
List<String> directiveUris(String source) => [
  for (final directive in _directive.allMatches(source))
    for (final literal in _literal.allMatches(directive.group(1)!)) literal.group(1) ?? literal.group(2)!,
];

/// Which of the workspace's own Dart files a file uses. Paths are relative to the workspace, with
/// `/`; SDK and pub.dev packages are not followed (`pubspec.lock` stands for them).
class ImportGraph {
  ImportGraph(this.root, this.packageFolders);

  /// The workspace's folder.
  final String root;

  /// Workspace package name → its folder (`vault` → `packages/vault`).
  final Map<String, String> packageFolders;

  final _uses = <String, List<String>>{};

  /// The files [file] names itself.
  List<String> uses(String file) => _uses[file] ??= _read(file);

  List<String> _read(String file) {
    final onDisk = File('$root/$file');
    if (!onDisk.existsSync()) return const [];
    return [for (final uri in directiveUris(onDisk.readAsStringSync())) ?resolve(file, uri)];
  }

  /// The workspace file [uri] means in [from], or null when it is the SDK's or a pub.dev package's.
  String? resolve(String from, String uri) {
    if (uri.startsWith('package:')) {
      final slash = uri.indexOf('/');
      if (slash < 0) return null;
      final folder = packageFolders[uri.substring('package:'.length, slash)];
      return folder == null ? null : '$folder/lib/${uri.substring(slash + 1)}';
    }
    if (uri.contains(':')) return null;
    return Uri.parse(from).resolve(uri).path;
  }

  /// [file] and everything it reaches. [follow] may refuse a step.
  Set<String> reach(String file, {bool Function(String from, String to)? follow}) {
    final seen = {file};
    final queue = [file];
    while (queue.isNotEmpty) {
      final from = queue.removeLast();
      for (final to in uses(from)) {
        if (!seen.contains(to) && (follow == null || follow(from, to))) {
          seen.add(to);
          queue.add(to);
        }
      }
    }
    return seen;
  }
}
