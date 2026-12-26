// Simulator only (scripts/test-ui.sh) — never run against a real vault. Two sides of
// the page on the test vault (mock files only): where the page has room (the iPad), a tab
// dragged out of the strip floats, the page's right half shows where it would open, a release
// opens the second side, the divider resizes it; where it hasn't (an iPhone) the tab stays in
// its strip and one strip holds both sides' tabs.
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/tab_drag.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a tab dragged out of the strip opens a second side', (tester) async {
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
    ProviderContainer container() => ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
    Workspace workspace() => container().read(workspaceProvider).requireValue;

    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    await showPage(tester);
    await pumpUntilIndexed(tester, await mockFileCount());
    final duo = [VaultPath('Projects/Duo/Duo launch.md'), VaultPath('Projects/Duo/Launch meeting.md')];
    container().read(workspaceProvider.notifier)
      ..open(NoteDestination(duo[0]))
      // From a link in the first (a phone's ‹ goes back there, internal 1218).
      ..open(NoteDestination(duo[1]), newTab: true, from: NoteDestination(duo[0]));
    await pumpUntil(tester, find.byKey(const Key('note-view')));
    await tester.pumpAndSettle();
    final b = workspace().activeId;
    if (find.byKey(const Key('phone-buttons')).evaluate().isNotEmpty) {
      // A phone has no tabs (internal 1183): the second note opens in the one tab, stacked
      // over the first, and ‹ goes back to it.
      expect(workspace().allTabs, hasLength(1));
      expect(workspace().activeTab.destination.title, duo[1].stem);
      await shot(tester, 'split-phone-stack');
      await tester.tap(find.byKey(const Key('tab-back')));
      await pumpMenu(tester);
      await tester.pumpAndSettle();
      expect(workspace().activeTab.destination.title, duo[0].stem);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      return;
    }
    final tab = find.byKey(ValueKey('tab-title-$b'));
    // An iPad upright folds its sidebar for the room.
    if (MediaQuery.sizeOf(tester.element(tab)).width >= 700 &&
        !tester.widget<TabDrag>(find.byType(TabDrag)).controller.enabled) {
      await tester.tap(find.byKey(const Key('toggle-sidebar')));
      await tester.pumpAndSettle();
    }
    // Whether the page has room for two sides (tabs tear off).
    final wide = tester.widget<TabDrag>(find.byType(TabDrag)).controller.enabled;

    final page = tester.getRect(find.byKey(ValueKey('pane-${workspace().pane.id}')));
    final from = tester.getCenter(tab);
    final to = wide ? Offset(page.left + page.width * 0.78, page.center.dy) : from + const Offset(0, 240);
    final gesture = await tester.startGesture(from, kind: PointerDeviceKind.touch);
    for (var i = 1; i <= 30; i++) {
      await gesture.moveTo(Offset.lerp(from, to, i / 30)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, 'split-floating');
    if (!wide) {
      expect(find.byKey(const Key('floating-tab')), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      // Two sides on a narrow page: one strip holds both sides' tabs; a tap shows the other.
      container().read(workspaceProvider.notifier).splitOff(b);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tab-strip')), findsOneWidget);
      await shot(tester, 'split-narrow');
      await tester.tap(find.byKey(ValueKey('tab-title-${workspace().panes[0].activeId}')));
      await tester.pumpAndSettle();
      expect(workspace().focused, 0);
      expect(workspace().isSplit, isTrue);
      await shot(tester, 'split-narrow-other');
    } else {
      expect(find.byKey(const Key('floating-tab')), findsOneWidget);
      expect(find.byKey(const Key('drop-preview')), findsOneWidget);
      await gesture.up();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await shot(tester, 'split-opening');
      await tester.pumpAndSettle();
      expect(workspace().isSplit, isTrue);
      expect(find.byKey(const Key('tab-strip')), findsNWidgets(2));
      await shot(tester, 'split-two-sides');

      final grip = find.byKey(const ValueKey('pane-divider-grip'));
      final held = await tester.startGesture(tester.getCenter(grip), kind: PointerDeviceKind.touch);
      for (var i = 0; i < 10; i++) {
        await held.moveBy(const Offset(-12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 400));
      await shot(tester, 'split-resizing');
      await held.up();
      await tester.pumpAndSettle();
      expect(workspace().split, lessThan(0.5));

      // The left side focused: its open tab and bar in the stronger tint.
      final left = tester.getRect(find.byKey(ValueKey('pane-${workspace().panes[0].id}')));
      // Above the screens' bar, which floats at the bottom left with the sidebar folded.
      await tester.tapAt(Offset(left.center.dx, left.bottom - 160));
      await tester.pumpAndSettle();
      expect(workspace().focused, 0);
      await shot(tester, 'split-left-focused');
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
