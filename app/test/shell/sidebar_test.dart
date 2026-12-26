// The compact shell (SidebarReveal): the window opens on Home, a phone's sidebar page (internal
// 1089), a row opens its page; Notes has no drawer on a phone (internal 1179: its left edge goes back,
// ⌃⌘S goes Home). To-do's and Calendar's side is a drawer over the page (internal 1076): edge swipes
// pull it out and push it back (a short one snaps back, a flick decides), ☰ and ⌃⌘S, a tap on the dim.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart' show CatMood, VaultPicture;
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import 'support.dart';

void main() {
  final notes = {'Ideas.md': '# Ideas\n\nA list.', 'Journal.md': '# Journal', 'Projects/Plan.md': '# Plan'};
  final sidebar = find.byKey(const Key('sidebar'));
  final back = find.byKey(const Key('tab-back')); // a note's ‹
  final page = find.byKey(const Key('todo-screen'));

  /// To-do, whose side is a drawer on a phone.
  Future<void> onTodo(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('nav-todo')));
    await tester.pumpAndSettle();
  }

  testWidgets('a compact window opens on Home, the sidebar’s page; a row opens its page', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    expect(sidebar, findsNothing);
    expect(find.byKey(const Key('home-page')).hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('open-vaults')), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
    // The vault's picture (internal DESIGN §5 "Vault icon"); a vault that isn't a git one looks at you.
    expect(tester.widget<VaultPicture>(find.byKey(const Key('vault-picture'))).mood, CatMood.calm);
    // The file tree shows the top of the vault, folders closed.
    expect(find.byKey(const ValueKey('sidebar-file-Projects')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-file-Ideas.md')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-file-Journal.md')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-file-Projects/Plan.md')), findsNothing);

    await tester.ensureVisible(sidebarRow('sidebar-file-Ideas.md'));
    await tester.pumpAndSettle();
    await tester.tap(sidebarRow('sidebar-file-Ideas.md'));
    await tester.pumpAndSettle();
    expect(back.hitTestable(), findsOneWidget);
    expect(pageTitle(tester), 'Ideas');

    // No drawer on a phone's Notes: no ☰, no edge strip; ⌃⌘S goes Home, the sidebar's page.
    expect(find.byKey(const Key('toggle-sidebar')), findsNothing);
    expect(find.byKey(const Key('reveal-edge-page')), findsNothing);
    expect(find.byKey(const Key('back-edge')), findsOneWidget, reason: 'the left edge goes back');
    await press(tester, LogicalKeyboardKey.keyS, meta: true, control: true);
    expect(sidebar, findsNothing);
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>());

    // Back goes Home.
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Home');
    expect(sidebar, findsNothing);
    await closeApp(tester);
  });

  testWidgets('To-do: edge swipes reveal its side and bring the page back', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    await onTodo(tester);
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(page.hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('reveal-edge-sidebar')), findsNothing);

    // Mid-swipe both are on screen, the drawer's edge under the finger.
    final swipe = await tester.startGesture(const Offset(4, 600));
    await swipe.moveBy(const Offset(40, 0));
    await swipe.moveBy(const Offset(100, 0));
    await tester.pump();
    expect(sidebar, findsOneWidget);
    expect(page.hitTestable(), findsOneWidget);
    await swipe.up();
    await tester.pumpAndSettle();
    expect(sidebar, findsNothing, reason: 'a short, slow swipe snaps back');
    expect(page.hitTestable(), findsOneWidget);

    await tester.timedDragFrom(const Offset(4, 600), Offset(width * 0.7, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(sidebar, findsOneWidget);
    expect(page.hitTestable(), findsNothing);

    // From the page's strip beside the drawer, back to the page.
    await tester.timedDragFrom(Offset(width - 4, 600), Offset(-width * 0.7, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(page.hitTestable(), findsOneWidget);
    expect(sidebar, findsNothing);

    // A flick decides however short it is.
    await tester.flingFrom(const Offset(4, 600), const Offset(80, 0), 1500);
    await tester.pumpAndSettle();
    expect(sidebar, findsOneWidget);
    await tester.flingFrom(Offset(width - 4, 600), const Offset(-80, 0), 1500);
    await tester.pumpAndSettle();
    expect(page.hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('To-do’s side is a drawer over the page, which stays put; a strip of the page beside it '
      'closes it; on the folded Duo it stops short of the strip (internal 1076)', (tester) async {
    for (final strip in [0.0, 40.0]) {
      await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(461, 900));
      await onTodo(tester);
      final dpr = tester.view.devicePixelRatio;
      tester.view.padding = FakeViewPadding(top: 47 * dpr, bottom: 34 * dpr, right: strip * dpr);
      tester.view.viewPadding = tester.view.padding;
      await tester.pumpAndSettle();
      final still = tester.getRect(page);

      await tester.tap(find.byKey(const Key('toggle-sidebar')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getRect(sidebar).left, lessThan(0), reason: 'sliding in from the left ($strip)');
      expect(tester.getRect(page), still, reason: 'the page stays where it is');
      await tester.pumpAndSettle();
      final drawer = tester.getRect(sidebar);
      expect(drawer.left, 0);
      expect(drawer.right, lessThan(461 - strip), reason: 'short of the screen’s edge and the strip');
      expect(
        461 - strip - drawer.right,
        greaterThanOrEqualTo(44),
        reason: 'the page beside it, a finger wide',
      );
      expect(tester.getRect(page), still);
      expect(page.hitTestable(), findsNothing, reason: 'the dim takes the touches');

      await tester.tapAt(Offset((drawer.right + 461 - strip) / 2, 450));
      await tester.pumpAndSettle();
      expect(sidebar, findsNothing);
      expect(page.hitTestable(), findsOneWidget);
      await closeApp(tester);
    }
  });

  testWidgets("a swipe from a thumb's width in reveals To-do's side, not only from the very edge", (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    await onTodo(tester);
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final strip = tester.getRect(find.byKey(const Key('reveal-edge-page')));
    expect(strip.width, 50, reason: '40 × the touch sizes (it was 20)');
    await tester.timedDragFrom(const Offset(44, 600), Offset(width * 0.7, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(sidebar, findsOneWidget);
    expect(page.hitTestable(), findsNothing);
    await closeApp(tester);
  });

  testWidgets('☰ and ⌃⌘S show and hide To-do’s side', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    await onTodo(tester);
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect(sidebar, findsOneWidget);
    expect(page.hitTestable(), findsNothing);
    await press(tester, LogicalKeyboardKey.keyS, meta: true, control: true);
    expect(page.hitTestable(), findsOneWidget);
    expect(sidebar, findsNothing);
    await press(tester, LogicalKeyboardKey.keyS, meta: true, control: true);
    expect(sidebar, findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a canvas page takes no edge swipe, not even back (it would draw)', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen());
    tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reveal-edge-page')), findsNothing);
    expect(find.byKey(const Key('back-edge')), findsNothing);
    await tester.timedDragFrom(const Offset(4, 600), const Offset(400, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(sidebar, findsNothing);
    expect(workspaceOf(tester).activeTab.destination, isA<CanvasDestination>());
    await closeApp(tester);
  });
}
