// Simulator only (scripts/test-ui.sh) — never run against a real vault. A walk on
// the test vault (mock files only): a folder opened in the sidebar's tree, a note tapped
// there opens; the window folds and unfolds as the Duo's (its width changed) and the note
// stays; back Home, then Settings.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';

import '../support.dart';

/// The folded Duo, then the open one (logical px).
const _folded = 461.0;
const _unfolded = 951.0;

/// The sidebar's tree rows under [folder] that are on screen.
Finder _rowsIn(String folder) => find
    .byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('sidebar-file-$folder/'),
    )
    .hitTestable();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the tree → a note → folded and unfolded → Home → Settings', (tester) async {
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
    await showPage(tester);
    await pumpUntilIndexed(tester, await mockFileCount());
    await tester.pumpAndSettle();

    // The tree: open the Daily folder, then tap its first note.
    await showSidebar(tester);
    final folder = find.byKey(const ValueKey('sidebar-file-Daily'));
    await reveal(tester, folder);
    await tester.tap(find.descendant(of: folder, matching: find.text('Daily')));
    await tester.pumpAndSettle();
    await pumpUntil(tester, _rowsIn('Daily'));
    await shot(tester, 'walk-tree');
    final note = _rowsIn('Daily')
        .evaluate()
        .map((e) => (e.widget.key! as ValueKey<String>).value)
        .firstWhere((key) => key.endsWith('.md'));
    await tester.tap(find.byKey(ValueKey(note)));
    await pumpUntil(tester, find.byKey(const Key('note-view')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-back')), findsOneWidget);
    final title = note.substring(note.lastIndexOf('/') + 1, note.length - 3);
    expect(find.text(title), findsWidgets);
    await shot(tester, 'walk-note');

    // Fold, unfold, then the device's own width: the note stays open.
    final view = tester.view;
    addTearDown(view.resetDevicePixelRatio); // also when it fails: the next flow's window
    final full = view.physicalSize.width / view.devicePixelRatio;
    for (final (name, width) in [('folded', _folded), ('unfolded', _unfolded), ('own', full)]) {
      view.devicePixelRatio = view.physicalSize.width / width;
      await tester.pumpAndSettle();
      await shot(tester, 'walk-$name');
      expect(find.byKey(const Key('note-view')), findsOneWidget, reason: name);
    }
    view.resetDevicePixelRatio();
    await tester.pumpAndSettle();

    // Back (to Home, where the vault opened), then Settings from the sidebar's round button.
    await tester.tap(find.byKey(const Key('tab-back')));
    await tester.pumpAndSettle();
    await sidebarToTop(tester); // a phone's Home is as far down as the tree was
    await pumpUntil(tester, homeNew);
    await shot(tester, 'walk-home');
    await showSidebar(tester);
    await openSettingsFromSidebar(tester);
    await pumpUntil(tester, find.byKey(const Key('settings-screen')));
    await tester.pumpAndSettle();
    expect(find.text('Vault'), findsWidgets);
    await shot(tester, 'walk-settings');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
