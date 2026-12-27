/// The import layering of internal PLAN §5.3 as pure functions, so the rules themselves are tested.
///
/// Paths are workspace-relative with `/` separators (`packages/vault/lib/vault.dart`,
/// `app/lib/features/library/tree.dart`).
library;

/// The app's package name (`app/pubspec.yaml`).
const String appPackage = 'note_duo';

/// Pure-Dart workspace packages → the workspace packages each may depend on.
const Map<String, Set<String>> pureDeps = {
  'obsidian_md': {},
  'vault': {},
  'json_canvas': {},
  'git_crypt': {},
  'vault_index': {'vault', 'obsidian_md'},
  'sync': {'git_crypt', 'vault', 'json_canvas', 'obsidian_md', 'study'},
  'pdf_ink': {'json_canvas'},
  'planner': {'obsidian_md'},
  'study': {},
  'theme_files': {},
  'caldav': {},
  'terminal_pty': {},
  'self_update': {},
};

/// Flutter workspace packages → the workspace packages each may depend on. Libraries for any
/// app: Flutter and third-party packages, never Riverpod, `dart:io` or the app.
const Map<String, Set<String>> flutterDeps = {
  // The components and theme engine on forui (internal 1248).
  'duo_ui': {'theme_files'},
};

/// What a Flutter workspace package may not import: app state and the platform.
const Set<String> flutterPackageBans = {'flutter_riverpod', 'riverpod', 'hooks_riverpod'};

/// The UI library the app reaches only through `duo_ui` (internal 1248).
const String uiLibrary = 'forui';

/// Packages that bring Flutter (and `dart:ui`) in. None may reach a pure package.
const Set<String> flutterPackages = {
  'flutter',
  'flutter_test',
  'flutter_driver',
  'flutter_localizations',
  'flutter_web_plugins',
  'integration_test',
  'sky_engine',
};

/// Layer of each top-level folder of `app/lib`: a folder imports only folders of the same or
/// a lower layer. Files at the root of `app/lib` (`main.dart`) are in the top layer.
const Map<String, int> appLayers = {
  'bootstrap': 3,
  'shell': 3,
  'features': 2,
  'editor': 1,
  'appearance': 1,
  'canvas': 1,
  'flashcards': 1,
  'kanban': 1,
  'planner_data': 1,
  'ink': 1,
  'surface': 1,
  'pdf': 1,
  'git_ui': 1,
  'renderers': 1,
  'workspace': 0,
  'services': 0,
  'design': 0,
  'platform': 0,
};

/// The order inside a layer: a folder imports only folders of its own layer that come before it,
/// so never one of the same number. (`git_ui` uses none of its layer, and none of them uses it.)
/// A folder not here has no order in its layer.
const Map<String, int> appOrder = {
  'renderers': 0,
  'appearance': 0,
  'ink': 0,
  'surface': 1,
  'editor': 2,
  'canvas': 3,
  'pdf': 3,
  'flashcards': 4,
  'kanban': 4,
  'planner_data': 4,
  'git_ui': 4,
  'platform': 0,
  'services': 1,
  'design': 2,
  'workspace': 2,
};

const int _rootLayer = 3;

/// Why [file] may not import [uri], or null when the import is allowed.
String? checkImport(String file, String uri) {
  final parts = file.split('/');
  if (parts.length >= 3 && parts[0] == 'packages') {
    if (flutterDeps.containsKey(parts[1])) {
      return _checkFlutterPackage(parts[1], uri, test: parts[2] == 'test');
    }
    return _checkPure(parts[1], uri);
  }
  if (parts.length >= 3 && parts[0] == 'app' && parts[1] == 'lib') {
    return _checkApp(parts.sublist(2), uri);
  }
  return null; // app/test, app/integration_test, tool/: no rules
}

String? _checkPure(String package, String uri) {
  if (uri == 'dart:ui' || uri.startsWith('dart:ui_web')) {
    return 'pure Dart package: no $uri';
  }
  final target = _packageOf(uri);
  if (target == null || target == package) return null;
  if (flutterPackages.contains(target)) return 'pure Dart package: no package:$target';
  if (target == appPackage) return 'packages never import the app';
  if (flutterDeps.containsKey(target)) return 'pure Dart package: no package:$target (Flutter)';
  final allowed = pureDeps[package];
  if (allowed == null) return 'unknown package "$package": add it to pureDeps';
  if (pureDeps.containsKey(target) && !allowed.contains(target)) {
    return '$package may not depend on $target (allowed: ${_list(allowed)})';
  }
  return null;
}

/// Its tests ([test]) may read files (the library's own sources).
String? _checkFlutterPackage(String package, String uri, {required bool test}) {
  if (uri == 'dart:io' && !test) {
    return '$package is a library for any app: no dart:io (the app passes in what it needs)';
  }
  final target = _packageOf(uri);
  if (target == null || target == package) return null;
  if (target == appPackage) return 'packages never import the app';
  if (flutterPackageBans.contains(target)) return '$package keeps no app state: no package:$target';
  final allowed = flutterDeps[package]!;
  if ((pureDeps.containsKey(target) || flutterDeps.containsKey(target)) && !allowed.contains(target)) {
    return '$package may not depend on $target (allowed: ${_list(allowed)})';
  }
  return null;
}

String? _checkApp(List<String> from, String uri) {
  if (_packageOf(uri) == uiLibrary) {
    return 'the app reaches $uiLibrary only through package:duo_ui (design/design.dart)';
  }
  if (uri == 'dart:io' && from.length > 1 && from.first == 'design') {
    return 'design is the look: no dart:io (platform/ and services/ hold what it needs)';
  }
  final List<String>? to;
  if (uri.startsWith('package:$appPackage/')) {
    to = uri.substring('package:$appPackage/'.length).split('/');
  } else if (!uri.contains(':')) {
    to = _resolve(from, uri);
    if (to == null) return 'relative import leaves app/lib';
  } else {
    return null; // dart:, pure packages and third-party packages
  }

  final fromArea = from.length == 1 ? null : from.first;
  final toArea = to.length == 1 ? null : to.first;
  for (final area in [fromArea, toArea]) {
    if (area != null && !appLayers.containsKey(area)) {
      return 'unknown app/lib folder "$area": add it to appLayers';
    }
  }

  if (fromArea == 'features' && toArea == 'features' && from[1] != to[1]) {
    return 'features never import each other (${from[1]} → ${to[1]}); '
        'navigate through the workspace notifier';
  }
  if (fromArea != toArea && appLayers[fromArea] == appLayers[toArea]) {
    final fromOrder = appOrder[fromArea], toOrder = appOrder[toArea];
    if (fromOrder != null && toOrder != null && toOrder >= fromOrder) {
      return '$fromArea may not import $toArea: only folders before it in their layer (appOrder)';
    }
  }
  final fromLayer = fromArea == null ? _rootLayer : appLayers[fromArea]!;
  final toLayer = toArea == null ? _rootLayer : appLayers[toArea]!;
  if (toLayer > fromLayer) {
    return '${fromArea ?? 'app/lib root'} (layer $fromLayer) may not import '
        '${toArea ?? 'app/lib root'} (layer $toLayer)';
  }
  return null;
}

/// Violations of the pure-package rules in pub's `.dart_tool/package_graph.json`: a Flutter
/// package anywhere in a pure package's dependency graph, or a forbidden workspace edge.
List<String> checkPackageGraph(Map<String, Object?> graph) {
  final deps = <String, List<String>>{};
  final devDeps = <String, List<String>>{};
  for (final entry in (graph['packages'] as List<Object?>? ?? const [])) {
    final package = entry as Map<String, Object?>;
    final name = package['name'] as String;
    deps[name] = _strings(package['dependencies']);
    devDeps[name] = _strings(package['devDependencies']);
  }

  final problems = <String>[];
  for (final package in flutterDeps.keys) {
    for (final dep in [...?deps[package], ...?devDeps[package]]) {
      if (dep == appPackage) problems.add('$package depends on the app');
      if (flutterPackageBans.contains(dep)) problems.add('$package depends on $dep');
      if ((pureDeps.containsKey(dep) || flutterDeps.containsKey(dep)) &&
          !flutterDeps[package]!.contains(dep)) {
        problems.add('$package may not depend on $dep (allowed: ${_list(flutterDeps[package]!)})');
      }
    }
  }
  for (final package in pureDeps.keys) {
    final direct = [...?deps[package], ...?devDeps[package]];
    for (final dep in direct) {
      if (dep == appPackage) problems.add('$package depends on the app');
      if (pureDeps.containsKey(dep) && !pureDeps[package]!.contains(dep)) {
        problems.add('$package may not depend on $dep (allowed: ${_list(pureDeps[package]!)})');
      }
    }
    final seen = <String>{};
    final queue = [...direct];
    while (queue.isNotEmpty) {
      final dep = queue.removeLast();
      if (!seen.add(dep)) continue;
      if (flutterPackages.contains(dep)) {
        problems.add('$package pulls in package:$dep');
        continue;
      }
      queue.addAll(deps[dep] ?? const []);
    }
  }
  return problems;
}

/// Flutter's widgets that lay out what they hold again at each frame, or keep the last content over the
/// next (internal DESIGN §7): only the two morphs may use them.
final _heavyMotion = RegExp(r'\b(AnimatedSize|AnimatedSwitcher|AnimatedCrossFade|SizeTransition)\(');
const heavyMotionFiles = {'packages/duo_ui/lib/src/morph.dart', 'packages/duo_ui/lib/src/light_morph.dart'};

/// The heavy motions in [source], the file at [path], with their offsets.
Iterable<({int offset, String name})> checkMotion(String path, String source) =>
    heavyMotionFiles.contains(path)
    ? const []
    : [for (final m in _heavyMotion.allMatches(source)) (offset: m.start, name: m.group(1)!)];

String? _packageOf(String uri) {
  if (!uri.startsWith('package:')) return null;
  final slash = uri.indexOf('/');
  return slash < 0 ? null : uri.substring('package:'.length, slash);
}

/// Resolves a relative [uri] against the folder of [from] (segments under `app/lib`).
List<String>? _resolve(List<String> from, String uri) {
  final path = from.sublist(0, from.length - 1);
  for (final segment in uri.split('/')) {
    if (segment == '..') {
      if (path.isEmpty) return null;
      path.removeLast();
    } else if (segment != '.' && segment.isNotEmpty) {
      path.add(segment);
    }
  }
  return path;
}

List<String> _strings(Object? value) => [...?(value as List<Object?>?)?.cast<String>()];

String _list(Set<String> names) => names.isEmpty ? 'none' : (names.toList()..sort()).join(', ');
