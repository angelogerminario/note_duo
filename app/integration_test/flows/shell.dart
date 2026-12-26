// Simulator only (scripts/test-ui.sh) — never run against a real vault. The shell on
// the test vault (mock files only): the compact window opens on the
// sidebar, an edge swipe mid-way, then the window's width changed as a fold or unfold of the
// Duo, an iPad's Split View and Slide Over: the tab, its place in the note and the page stay.
// On the iPad (regular), the column folds away and a menu is a popover.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/editor/view/block_line.dart';
import 'package:note_duo/editor/view/editor_page.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/tab_page.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../support.dart';

/// Window widths (logical px): an iPad's Slide Over, the folded Duo, an iPad's Split View half,
/// the narrowest regular window, the open Duo.
const widths = [320.0, 461.0, 595.0, 700.0, 951.0];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the sidebar under the page, edge swipes, and folding keeps the place', (tester) async {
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
    await pumpUntil(tester, find.byKey(const Key('open-vaults')));
    await tester.pumpAndSettle();
    final view = tester.view;
    addTearDown(view.resetDevicePixelRatio); // also when it fails: the next flow's window
    final full = view.physicalSize / view.devicePixelRatio;
    final compact = full.width < 700;
    await shot(tester, compact ? 'shell-sidebar' : 'shell-regular-home');
    await showPage(tester);
    await pumpUntilIndexed(tester, await mockFileCount());

    // The long note, scrolled down.
    final container = ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
    container.read(workspaceProvider.notifier).open(NoteDestination(VaultPath('Demo/Long note.md')));
    await pumpUntil(tester, find.byKey(const Key('note-view')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const Key('note-view')), const Offset(0, -600));
    await tester.pumpAndSettle();
    ScrollPosition scroll() => tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const Key('note-view')), matching: find.byType(Scrollable)),
        )
        .position;
    expect(scroll().pixels, greaterThan(0));

    // A block's top, from the page's top (a wide window's is under the editing toolbar).
    double topOf(Element block) =>
        (block.renderObject! as RenderBox).localToGlobal(Offset.zero).dy -
        tester.getTopLeft(find.byType(EditorPage)).dy;
    Iterable<Element> blocks() => find.byType(BlockLine).evaluate();
    int startOf(Element block) => (block.widget as BlockLine).block.start;
    final page = tester.state(find.byType(TabPage));
    final tab = container.read(workspaceProvider).requireValue.activeTab.id;
    await shot(tester, compact ? 'shell-note' : 'shell-regular-note');

    if (compact) {
      // Half way through a swipe from the left edge: the page under the finger, the one it goes
      // back to under it (internal 1221); back to the edge: the same page.
      final swipe = await tester.startGesture(Offset(4, full.height / 2));
      await swipe.moveBy(const Offset(30, 0));
      await swipe.moveBy(Offset(full.width * 0.45 - 30, 0));
      await tester.pump();
      await shot(tester, 'shell-swipe');
      await swipe.moveBy(Offset(-full.width * 0.45, 0));
      await swipe.up();
      await tester.pumpAndSettle();
    } else {
      await tester.longPress(find.byKey(const Key('tab-back')));
      await pumpMenu(tester);
      expect(find.byKey(const Key('back-menu')), findsOneWidget);
      await shot(tester, 'shell-popover');
      // A tap outside closes the menu (its barrier takes the tap: nothing under it gets it).
      final strip = tester.getRect(find.byKey(const Key('tab-strip')));
      await tester.tapAt(Offset(strip.right - 20, strip.center.dy));
      await pumpMenu(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('back-menu')), findsNothing);
      await tester.tap(find.byKey(const Key('toggle-sidebar')));
      await tester.pumpAndSettle();
      await shot(tester, 'shell-column-folded');
      await tester.tap(find.byKey(const Key('toggle-sidebar')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('tab-back')), findsOneWidget);

    // Narrower and wider windows, then the device's own again. A window is resized through
    // the pixel ratio: the engine never shows a frame of another size than the screen, so each
    // screenshot is the layout at that width, zoomed in or out to fill the screen. The first
    // block whose top is in view stays where it is (the editor keeps it, internal 334), also
    // as a phone's page, its title above the blocks, swaps for a regular one; the scroll offset
    // changes as the blocks above it rewrap.
    // In view is below the note's top inset (a phone's note runs under the status bar, internal
    // 1182); a width made through the pixel ratio shrinks or grows the screen's inset too, which
    // a real window doesn't: the block keeps its distance below the inset.
    double inset() => MediaQuery.paddingOf(tester.element(find.byType(EditorPage))).top;
    for (final width in [...widths, full.width]) {
      final first = blocks().firstWhere((b) => topOf(b) - inset() >= -0.5);
      final (start, top) = (startOf(first), topOf(first) - inset());
      view.devicePixelRatio = view.physicalSize.width / width;
      await tester.pumpAndSettle();
      await shot(tester, 'shell-width-${width.round()}');
      expect(find.byKey(const Key('tab-back')), findsOneWidget, reason: '$width wide');
      expect(tester.state(find.byType(TabPage)), same(page));
      expect(container.read(workspaceProvider).requireValue.activeTab.id, tab);
      final again = blocks().where((b) => startOf(b) == start);
      expect(again, hasLength(1), reason: '$width wide: the top block is still built');
      expect(topOf(again.single) - inset(), moreOrLessEquals(top, epsilon: 0.5), reason: '$width wide');
    }
    view.resetDevicePixelRatio();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
