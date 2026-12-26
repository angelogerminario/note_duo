// "Show in Finder" (internal 389): a file's and a folder's menu, and the command palette
// for the open file, show it in the platform's file manager by its path on disk. Not in an
// encrypted local vault (its files are ciphertext there), nor where the platform has no
// file manager. Mock files in memory; a fake file manager.
import 'dart:io' show Platform;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart' show RecoveryPhrase, VaultKeyRecord;
import 'package:note_duo/platform/file_reveal.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart' show nativePath;

import '../../shell/support.dart';

final class FakeReveal implements FileReveal {
  final shown = <(String, bool)>[];

  @override
  String get place => 'Finder';

  @override
  Future<bool> reveal(String path, {required bool folder}) async {
    shown.add((path, folder));
    return true;
  }
}

Finder _row(String path) => find.byKey(ValueKey('sidebar-file-$path'));

/// Holds [path]'s row still and lets go: its menu.
Future<void> _menuOf(WidgetTester tester, String path) async {
  await tester.longPress(_row(path));
  await tester.pumpAndSettle();
}

Future<void> _closeMenu(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
}

void main() {
  final notes = {'Ideas.md': '# Ideas', 'Projects/Plan.md': '# Plan'};

  testWidgets('a file\'s menu and a folder\'s show them in Finder, by their path on disk', (tester) async {
    final reveal = FakeReveal();
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      sidebarFirst: true,
      reveal: reveal,
      size: treeWindow,
    );

    await _menuOf(tester, 'Ideas.md');
    expect(find.text('Show in Finder'), findsOneWidget);
    await tester.tap(find.byKey(const Key('menu-reveal')));
    await tester.pumpAndSettle();
    expect(reveal.shown, [(nativePath('/memory/Alpha/Ideas.md', windows: Platform.isWindows), false)]);

    await _menuOf(tester, 'Projects');
    await tester.tap(find.byKey(const Key('menu-reveal')));
    await tester.pumpAndSettle();
    expect(reveal.shown.last, (nativePath('/memory/Alpha/Projects', windows: Platform.isWindows), true));
    await closeApp(tester);
  });

  testWidgets('the command palette shows the open file', (tester) async {
    final reveal = FakeReveal();
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), reveal: reveal, size: treeWindow);
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    final dialog = find.byKey(const Key('command-dialog'));
    await tester.enterText(find.descendant(of: dialog, matching: find.byType(EditableText)), 'finder');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Show “Plan” in Finder'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    expect(reveal.shown, [
      (nativePath('/memory/Alpha/Projects/Plan.md', windows: Platform.isWindows), false),
    ]);
    await closeApp(tester);
  });

  testWidgets('no file manager: no item', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await _menuOf(tester, 'Ideas.md');
    expect(find.byKey(const Key('menu-open-new-tab')), findsOneWidget);
    expect(find.byKey(const Key('menu-reveal')), findsNothing);
    await _closeMenu(tester);
    await closeApp(tester);
  });

  testWidgets('an encrypted vault has no item: its files are ciphertext on disk', (tester) async {
    final reveal = FakeReveal();
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      sidebarFirst: true,
      reveal: reveal,
      size: treeWindow,
    );
    final container = ProviderScope.containerOf(tester.element(_row('Ideas.md')));
    final encryption = container.read(openVaultProvider).value!.encryption!;
    await encryption.turnOn(VaultKeyRecord.fromPhrase(RecoveryPhrase.generate()));
    await tester.pumpAndSettle();

    await _menuOf(tester, 'Ideas.md');
    expect(find.byKey(const Key('menu-open-new-tab')), findsOneWidget);
    expect(find.byKey(const Key('menu-reveal')), findsNothing);
    await _closeMenu(tester);

    await encryption.turnOff();
    await tester.pumpAndSettle();
    await _menuOf(tester, 'Ideas.md');
    expect(find.byKey(const Key('menu-reveal')), findsOneWidget, reason: 'turned off: plain files again');
    await _closeMenu(tester);
    await closeApp(tester);
  });
}
