import 'package:layer_check/layer_check.dart';
import 'package:test/test.dart';

void main() {
  group('pure packages', () {
    test('never import Flutter or dart:ui', () {
      const file = 'packages/obsidian_md/lib/src/split.dart';
      expect(checkImport(file, 'package:flutter/widgets.dart'), contains('no package:flutter'));
      expect(checkImport(file, 'dart:ui'), contains('no dart:ui'));
      expect(checkImport('packages/vault/test/a_test.dart', 'package:flutter_test/flutter_test.dart'),
          isNotNull);
    });

    test('may use dart: libraries, themselves and third-party packages', () {
      const file = 'packages/vault/lib/src/fs.dart';
      expect(checkImport(file, 'dart:io'), isNull);
      expect(checkImport(file, 'package:vault/src/path.dart'), isNull);
      expect(checkImport(file, 'package:path/path.dart'), isNull);
      expect(checkImport(file, 'src/path.dart'), isNull);
    });

    test('follow the allowed workspace edges', () {
      expect(checkImport('packages/vault_index/lib/a.dart', 'package:vault/vault.dart'), isNull);
      expect(checkImport('packages/vault_index/lib/a.dart', 'package:obsidian_md/x.dart'), isNull);
      expect(checkImport('packages/sync/lib/a.dart', 'package:git_crypt/git_crypt.dart'), isNull);
      expect(checkImport('packages/vault_index/lib/a.dart', 'package:sync/sync.dart'),
          contains('may not depend on sync'));
      expect(checkImport('packages/obsidian_md/lib/a.dart', 'package:vault/vault.dart'),
          contains('allowed: none'));
    });

    test('never import the app', () {
      expect(checkImport('packages/vault/lib/a.dart', 'package:note_duo/main.dart'),
          contains('never import the app'));
    });

    test('an unknown package must be declared', () {
      expect(checkImport('packages/newthing/lib/a.dart', 'package:vault/vault.dart'),
          contains('add it to pureDeps'));
    });
  });

  group('Flutter packages (duo_ui)', () {
    const file = 'packages/duo_ui/lib/src/menus.dart';

    test('use Flutter, forui and their allowed workspace packages', () {
      expect(checkImport(file, 'package:flutter/widgets.dart'), isNull);
      expect(checkImport(file, 'package:forui/forui.dart'), isNull);
      expect(checkImport(file, 'package:theme_files/theme_files.dart'), isNull);
      expect(checkImport(file, 'dart:ui'), isNull);
      expect(checkImport(file, 'tokens.dart'), isNull);
    });

    test('keep no app state and no platform', () {
      expect(checkImport(file, 'package:flutter_riverpod/flutter_riverpod.dart'), contains('no app state'));
      expect(checkImport(file, 'dart:io'), contains('no dart:io'));
      expect(checkImport('packages/duo_ui/test/a_test.dart', 'dart:io'), isNull, reason: 'its tests may');
      expect(checkImport(file, 'package:note_duo/services/services.dart'), contains('never import the app'));
      expect(checkImport(file, 'package:vault/vault.dart'), contains('may not depend on vault'));
    });

    test('pure packages never import them', () {
      expect(checkImport('packages/vault/lib/a.dart', 'package:duo_ui/duo_ui.dart'), contains('Flutter'));
    });
  });

  group('app/lib', () {
    test('reaches forui only through duo_ui', () {
      expect(checkImport('app/lib/features/home/home.dart', 'package:forui/forui.dart'),
          contains('only through package:duo_ui'));
      expect(checkImport('app/lib/design/design.dart', 'package:forui/forui.dart'), isNotNull);
      expect(checkImport('app/lib/features/home/home.dart', 'package:duo_ui/duo_ui.dart'), isNull);
      expect(checkImport('app/test/a_test.dart', 'package:forui/forui.dart'), isNull);
    });

    test('design has no dart:io', () {
      expect(checkImport('app/lib/design/vault_labels.dart', 'dart:io'), contains('no dart:io'));
      expect(checkImport('app/lib/services/a.dart', 'dart:io'), isNull);
    });

    test('features never import each other', () {
      const file = 'app/lib/features/library/tree.dart';
      expect(checkImport(file, 'package:note_duo/features/search/search.dart'),
          contains('library → search'));
      expect(checkImport(file, '../search/search.dart'), contains('library → search'));
      expect(checkImport(file, 'tree_row.dart'), isNull);
      expect(checkImport(file, '../library/tree_row.dart'), isNull);
    });

    test('lower layers never import higher ones', () {
      expect(checkImport('app/lib/editor/a.dart', 'package:note_duo/features/home/home.dart'),
          contains('may not import features'));
      expect(checkImport('app/lib/design/tokens.dart', '../editor/block.dart'),
          contains('may not import editor'));
      expect(checkImport('app/lib/workspace/tabs.dart', '../shell/shell.dart'), isNotNull);
      expect(checkImport('app/lib/editor/a.dart', '../main.dart'), isNotNull);
    });

    test('inside a layer, only what comes before', () {
      expect(checkImport('app/lib/pdf/a.dart', '../surface/zoom_pill.dart'), isNull);
      expect(checkImport('app/lib/pdf/a.dart', '../canvas/canvas.dart'),
          contains('pdf may not import canvas'));
      expect(checkImport('app/lib/canvas/a.dart', '../editor/editor.dart'), isNull);
      expect(checkImport('app/lib/editor/embed.dart', '../canvas/mini_canvas.dart'),
          contains('editor may not import canvas'));
      expect(checkImport('app/lib/kanban/a.dart', '../flashcards/a.dart'), isNotNull);
      expect(checkImport('app/lib/services/a.dart', '../platform/a.dart'), isNull);
      expect(checkImport('app/lib/platform/a.dart', '../services/a.dart'),
          contains('platform may not import services'));
    });

    test('every folder of a layer that has an order is in it', () {
      for (final layer in {for (final area in appOrder.keys) appLayers[area]}) {
        for (final MapEntry(key: area, value: of) in appLayers.entries) {
          if (of == layer) expect(appOrder, contains(area));
        }
      }
    });

    test('higher layers are allowed', () {
      expect(checkImport('app/lib/features/home/home.dart', '../../workspace/tabs.dart'), isNull);
      expect(checkImport('app/lib/shell/shell.dart', '../features/library/library.dart'), isNull);
      expect(checkImport('app/lib/main.dart', 'bootstrap/note_duo_app.dart'), isNull);
      expect(checkImport('app/lib/editor/a.dart', 'package:obsidian_md/obsidian_md.dart'), isNull);
      expect(checkImport('app/lib/editor/a.dart', 'package:flutter/widgets.dart'), isNull);
    });

    test('unknown folders and escaping imports are reported', () {
      expect(checkImport('app/lib/misc/a.dart', 'b.dart'), contains('unknown app/lib folder'));
      expect(checkImport('app/lib/main.dart', '../test/x.dart'), contains('leaves app/lib'));
    });

    test('tests and tools have no rules', () {
      expect(checkImport('app/test/a_test.dart', 'package:note_duo/features/x/y.dart'), isNull);
      expect(checkImport('tool/layer_check/bin/a.dart', 'package:flutter/widgets.dart'), isNull);
    });
  });

  group('package graph', () {
    Map<String, Object?> graph(List<Map<String, Object?>> packages) => {'packages': packages};
    Map<String, Object?> pkg(String name, [List<String> deps = const [], List<String> dev = const []]) =>
        {'name': name, 'dependencies': deps, 'devDependencies': dev};

    test('a clean graph passes', () {
      expect(
        checkPackageGraph(graph([
          pkg('vault_index', ['vault', 'sqlite3'], ['test']),
          pkg('vault'),
          pkg('sqlite3', ['ffi']),
          pkg('ffi'),
          pkg('test'),
          pkg('note_duo', ['flutter', 'vault_index']),
          pkg('flutter', ['sky_engine']),
        ])),
        isEmpty,
      );
    });

    test('finds Flutter deep in a pure package graph', () {
      expect(
        checkPackageGraph(graph([
          pkg('obsidian_md', ['fancy']),
          pkg('fancy', ['flutter']),
          pkg('flutter', ['sky_engine']),
        ])),
        ['obsidian_md pulls in package:flutter'],
      );
    });

    test('keeps duo_ui off Riverpod, the app and other workspace packages', () {
      expect(
        checkPackageGraph(graph([
          pkg('duo_ui', ['flutter', 'forui', 'theme_files', 'flutter_riverpod', 'vault']),
          pkg('flutter', ['sky_engine']),
          pkg('theme_files'),
          pkg('vault'),
        ])),
        unorderedEquals([
          'duo_ui depends on flutter_riverpod',
          'duo_ui may not depend on vault (allowed: theme_files)',
        ]),
      );
    });

    test('finds Flutter in dev dependencies and forbidden workspace edges', () {
      expect(
        checkPackageGraph(graph([
          pkg('vault', ['obsidian_md'], ['flutter_test']),
          pkg('obsidian_md'),
        ])),
        unorderedEquals([
          'vault may not depend on obsidian_md (allowed: none)',
          'vault pulls in package:flutter_test',
        ]),
      );
    });
  });

  test('refuses the animations that lay out at each frame, but in the two morphs', () {
    const source = 'child: AnimatedSize(\n  child: AnimatedOpacity(opacity: 1),\n)';
    expect([for (final m in checkMotion('app/lib/shell/shell.dart', source)) m.name], ['AnimatedSize']);
    expect(checkMotion('packages/duo_ui/lib/src/morph.dart', source), isEmpty);
    expect(checkMotion('packages/duo_ui/lib/src/light_morph.dart', source), isEmpty);
  });
}
