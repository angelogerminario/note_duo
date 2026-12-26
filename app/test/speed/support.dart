import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/block_line.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:obsidian_md/mock_vault.dart';
import 'package:obsidian_md/obsidian_md.dart' show frontmatterEnd;

import '../shell/support.dart';

export '../shell/support.dart';

/// The widgets built while something happened, by their type's name: Flutter's and forui's too.
final class Builds {
  final _byType = <String, int>{};

  int get total => _byType.values.fold(0, (sum, n) => sum + n);
  int operator [](String type) => _byType[type] ?? 0;

  /// The note's blocks.
  int get blocks => this['$BlockLine'];

  /// The file tree's rows.
  int get rows => this['_TreeRow'];

  @override
  String toString() => '$total builds, $blocks blocks, $rows tree rows';
}

/// The widgets built during [action]. With SPEED_COUNTS=1 in the environment they are printed (the
/// before and after of a speed fix).
Future<Builds> builds(String what, Future<void> Function() action) async {
  final found = Builds();
  final was = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (e, _) =>
      found._byType.update('${e.widget.runtimeType}', (n) => n + 1, ifAbsent: () => 1);
  try {
    await action();
  } finally {
    debugOnRebuildDirtyWidget = was;
  }
  if (Platform.environment['SPEED_COUNTS'] == '1') {
    const flutters = {
      'Semantics', 'Padding', 'Builder', 'Listener', 'MouseRegion', 'RawGestureDetector', //
      'GestureDetector', 'Focus', 'Actions', 'Text', 'Icon', 'Container', 'AnimatedBuilder',
    };
    final top = found._byType.entries.where((e) => !flutters.contains(e.key)).toList()
      ..sort((a, b) => b.value - a.value);
    debugPrint('$what: $found');
    if (Platform.environment['SPEED_TYPES'] == '1') {
      debugPrint('    ${top.take(45).map((e) => '${e.key} ${e.value}').join(', ')}');
    }
  }
  return found;
}

/// A note of about [lines] lines, made of mock notes: every kind of block.
String longNote(int lines) {
  final b = StringBuffer('---\ntags: [long]\n---\n# Long note\n');
  var n = 4;
  for (final m in mockVault(count: 3000)) {
    if (!m.expected.exact || m.text.contains('\r')) continue;
    final text = '${m.text.substring(frontmatterEnd(m.text) ?? 0).trimRight()}\n\n';
    b.write(text);
    n += '\n'.allMatches(text).length;
    if (n >= lines) break;
  }
  return b.toString();
}

const desktop = Size(1400, 900), phone = Size(393, 852);

/// A test in the app at [size] (a Mac's window, or a phone's screen with its insets), on a vault of
/// mock notes: "Mid" and "Long" (about 400 and 5,000 lines), and a folder "Big" of 400 notes.
void speedTest(String description, Size size, Future<void> Function(WidgetTester t) body) =>
    testWidgets(description, (t) async {
      final small = size.width < 600;
      debugDefaultTargetPlatformOverride = small ? TargetPlatform.iOS : TargetPlatform.macOS;
      if (small) {
        t.view.padding = const FakeViewPadding(top: 118, bottom: 68);
        t.view.viewPadding = const FakeViewPadding(top: 118, bottom: 68);
      }
      // The test font is wide: the mock notes' formulas don't fit a phone. Not what is tested here.
      final report = FlutterError.onError;
      FlutterError.onError = (d) => '${d.exception}'.contains('overflowed') ? null : report?.call(d);
      try {
        await pumpNoteDuo(
          t,
          await hostWith({
            for (final m in mockVault(count: 60)) m.path: m.text,
            for (var i = 0; i < 400; i++) 'Big/Note ${'$i'.padLeft(3, '0')}.md': 'Words of note $i\n',
            'AA/Mid.md': longNote(400),
            'AA/Long.md': longNote(5000),
          }),
          alphaOpen(),
          size: size,
        );
        await body(t);
        await closeApp(t);
      } finally {
        FlutterError.onError = report;
        debugDefaultTargetPlatformOverride = null;
      }
    });

/// Opens [path] in the tab on show, and waits until its page is still. A long note is split in an
/// isolate: real time passes too.
Future<void> openNote(WidgetTester t, String path, {bool newTab = false}) async {
  tabsOf(t).open(note(path), newTab: newTab);
  await t.pump();
  for (var i = 0; i < 200 && find.byType(NoteEditor).evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 50));
  }
  await still(t);
}

/// Two seconds and a half: saves, the index and every motion are over.
Future<void> still(WidgetTester t) async {
  for (var i = 0; i < 50; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

NoteEditorState editorOf(WidgetTester t) => t.state<NoteEditorState>(find.byType(NoteEditor));
