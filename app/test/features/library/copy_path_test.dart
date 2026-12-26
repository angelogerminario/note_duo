// Copy Path and Copy Full Path (internal 1161): a file's and a folder's menu copy the path
// from the vault's folder everywhere, and on a computer the path on disk too (where Show in
// Finder reaches); the command palette does both for the open file. Mock files in memory; a
// fake file manager and clipboard.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/vault.dart' show nativePath;

import '../../canvas/board_bar_test.dart' show FakeClipboard;
import '../../shell/support.dart';
import 'show_in_finder_test.dart' show FakeReveal;

final _notes = {'Ideas.md': '# Ideas', 'Projects/Plan.md': '# Plan'};

/// [path]'s row's menu: a right click on a computer, a hold on a touch screen.
Future<void> _menuOf(WidgetTester tester, String path) async {
  final row = find.byKey(ValueKey('sidebar-file-$path'));
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    await tester.tap(row, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
  } else {
    await tester.longPress(row);
  }
  await tester.pumpAndSettle();
}

/// [path]'s row's menu, then [item] in it.
Future<void> _choose(WidgetTester tester, String path, String item) async {
  await _menuOf(tester, path);
  await tester.tap(find.byKey(Key(item)));
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, {bool reveal = true}) async => pumpNoteDuo(
  tester,
  await hostWith(_notes),
  alphaOpen(),
  sidebarFirst: true,
  reveal: reveal ? FakeReveal() : null,
  size: treeWindow,
);

void main() {
  testWidgets('on a computer: a file’s and a folder’s path, from the vault and on disk', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final clipboard = FakeClipboard(tester);
    await _open(tester);

    await _choose(tester, 'Ideas.md', 'menu-copy-path');
    expect(clipboard.text, 'Ideas.md');
    await _choose(tester, 'Ideas.md', 'menu-copy-full-path');
    expect(clipboard.text, nativePath('/memory/Alpha/Ideas.md', windows: Platform.isWindows));
    await _choose(tester, 'Projects', 'menu-copy-path');
    expect(clipboard.text, 'Projects');
    await _choose(tester, 'Projects', 'menu-copy-full-path');
    expect(clipboard.text, nativePath('/memory/Alpha/Projects', windows: Platform.isWindows));
    await closeApp(tester);
  });

  testWidgets('on a phone or a tablet: Copy Path only', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final clipboard = FakeClipboard(tester);
    await _open(tester);
    await _menuOf(tester, 'Ideas.md');
    expect(find.byKey(const Key('menu-reveal')), findsOneWidget, reason: 'Show in Files');
    expect(find.byKey(const Key('menu-copy-full-path')), findsNothing);
    await tester.tap(find.byKey(const Key('menu-copy-path')));
    await tester.pumpAndSettle();
    expect(clipboard.text, 'Ideas.md');
    await closeApp(tester);
  });

  testWidgets('no file manager: Copy Path still, no full path', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _open(tester, reveal: false);
    await _menuOf(tester, 'Ideas.md');
    expect(find.byKey(const Key('menu-copy-path')), findsOneWidget);
    expect(find.byKey(const Key('menu-copy-full-path')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await closeApp(tester);
  });

  testWidgets('the command palette copies the open file’s paths', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final clipboard = FakeClipboard(tester);
    await _open(tester);
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    Future<void> run(String query, String title) async {
      await press(tester, LogicalKeyboardKey.keyP, meta: true);
      final dialog = find.byKey(const Key('command-dialog'));
      await tester.enterText(find.descendant(of: dialog, matching: find.byType(EditableText)), query);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }

    await run('copy path', 'Copy Path of “Plan”');
    expect(clipboard.text, 'Projects/Plan.md');
    await run('full path', 'Copy Full Path of “Plan”');
    expect(clipboard.text, nativePath('/memory/Alpha/Projects/Plan.md', windows: Platform.isWindows));
    await closeApp(tester);
  });
}
