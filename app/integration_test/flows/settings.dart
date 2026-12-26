// Simulator only (scripts/test-ui.sh) — never run against a real vault. Settings as a
// screen of its own, on an iPhone (the list and its pages) or an iPad (the sidebar of pages),
// with `--dart-define=SHOTS=true` pauses for screenshots. Mock files only.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';

import '../support.dart';

Finder _key(String key) => find.byKey(Key(key));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Settings: its pages, in the layout of the device', (tester) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs), noNotifications],
        child: const NoteDuoApp(),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    final notes = await mockFileCount();
    await showPage(tester);
    await pumpUntilIndexed(tester, notes);

    await showSidebar(tester);
    await openSettingsFromSidebar(tester);
    await pumpUntil(tester, _key('settings-screen'));
    await tester.pumpAndSettle();
    final wide = tester.any(_key('settings-sidebar'));
    if (wide) {
      expect(_key('settings-vault-page'), findsOneWidget);
      await shot(tester, 'settings-wide-vault');
      for (final page in ['appearance', 'editor', 'git', 'lock', 'about']) {
        await tester.tap(find.descendant(of: _key('settings-nav-$page'), matching: find.byType(Icon)).first);
        await tester.pumpAndSettle();
        expect(_key('settings-$page-page'), findsOneWidget);
        await shot(tester, 'settings-wide-$page');
      }
    } else {
      expect(_key('settings-root'), findsOneWidget);
      await shot(tester, 'settings-list');
      await tester.scrollUntilVisible(
        _key('open-gallery'),
        300,
        scrollable: find.descendant(of: _key('settings-screen'), matching: find.byType(Scrollable)).first,
      );
      await tester.pumpAndSettle();
      await shot(tester, 'settings-list-end');
      for (final row in ['settings-appearance', 'settings-editor', 'settings-error-log']) {
        await tapVisible(tester, _key(row));
        await tester.pumpAndSettle();
        await shot(tester, row);
        // Back to the list: the error log is About's page, two pages down.
        for (var i = 0; i < 2 && !tester.any(_key('settings-root')); i++) {
          await tapVisible(tester, _key('settings-back'));
          await tester.pumpAndSettle();
        }
        expect(_key('settings-root'), findsOneWidget);
      }
    }
    // The window closes with its ×, the screen with Back.
    await tapVisible(tester, _key(wide ? 'floating-window-close' : 'settings-back'));
    await tester.pumpAndSettle();
    expect(_key('settings-screen'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
