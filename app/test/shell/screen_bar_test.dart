// The screens' bar, bigger, floating at the screen's bottom left while the sidebar is hidden: one
// bar gliding between there and the sidebar's bottom; the page keeps room under it; not over a
// canvas; out of the way of a page's own bar and of the inspector. Floating it rests as the
// screen's circle, opened by a tap; it sinks out of the way, never fades.
// A phone's bar: `phone_nav_test.dart`.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import 'support.dart';

final bar = find.byKey(const Key('screen-bar'));
final todo = find.byKey(const Key('todo-screen'));

/// The sidebar's button: in the sidebar while it shows, in the screen's own bar while it is away.
Finder get toggle => find
    .byWidgetPredicate(
      (w) => w.key == const Key('screen-toggle-sidebar') || w.key == const Key('toggle-sidebar'),
    )
    .hitTestable();
Finder nav(String screen) => find.byKey(Key('nav-$screen'));
final circle = find.byKey(FloatingNavBar.circleKey);

/// Opens the minimized bar from its circle.
Future<void> openBar(WidgetTester tester) async {
  await tester.tap(circle);
  await tester.pumpAndSettle();
}

/// The bar's place: its slot sinks below the screen to go away.
Rect slot(WidgetTester tester) => tester.getRect(find.byKey(const Key('screen-bar-slot')));

ShellNotifier shell(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(WorkspaceScreen, skipOffstage: false)),
).read(shellProvider.notifier);

double scale(WidgetTester tester) => SizeScale.of(tester.element(bar));

const window = Size(1200, 800);

/// A regular window with its sidebar folded, on To-do: the bar floats at the bottom left.
Future<void> foldedOnTodo(WidgetTester tester) async {
  await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: window);
  await tester.tap(nav('todo'));
  await tester.pumpAndSettle();
  await tester.tap(toggle);
  await tester.pumpAndSettle();
  expect(todo, findsOneWidget);
  expect(circle, findsOneWidget, reason: 'floating, it rests as the circle');
}

const notes = {'Plan.md': '# Plan\n\nThe plan.', 'Board.canvas': '{"nodes":[],"edges":[]}'};

void main() {
  testWidgets('bigger: with touch sizes, items big enough to hit', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    expect(scale(tester), 1.25, reason: "the test's platform has touch sizes");
    for (final screen in ['notes', 'todo', 'calendar']) {
      expectHittable(tester, nav(screen));
    }
  });

  testWidgets('a regular window, the sidebar folded: at the window\'s bottom left, the page keeping room '
      'under it; back in the middle of the sidebar\'s bottom as it opens', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    await tester.tap(nav('todo'));
    await tester.pumpAndSettle();
    expect(MediaQuery.paddingOf(tester.element(todo)).bottom, 0, reason: 'in the sidebar: no room needed');

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expectAtLeft(tester, bar);
    expectAtBottom(tester, bar);
    expectRoomUnder(tester, todo, bar);
    await openBar(tester);
    await tester.tap(nav('notes'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-strip')), findsOneWidget, reason: 'picked over the page');

    shell(tester).toggleSidebar();
    await tester.pumpAndSettle();
    final sidebar = tester.getRect(find.byKey(const Key('sidebar')));
    expect(tester.getRect(bar).center.dx, moreOrLessEquals(sidebar.center.dx, epsilon: 0.5));
    expectAtBottom(tester, bar);
  });

  testWidgets('a canvas: no bar over it, only in the sidebar', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: window);
    tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
    await tester.pumpAndSettle();
    shell(tester).setSidebarShown(false);
    await tester.pumpAndSettle();
    expect(bar.hitTestable(), findsNothing);
    shell(tester).setSidebarShown(true);
    await tester.pumpAndSettle();
    expect(bar.hitTestable(), findsOneWidget);
    expect(circle, findsNothing, reason: 'never minimized');
    final rest = slot(tester);

    // As the sidebar goes, the bar sinks below the screen, whole (no Opacity over the frost).
    shell(tester).setSidebarShown(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final sinking = slot(tester);
    expect(sinking.top, greaterThan(rest.top));
    expect(sinking.size, rest.size);
    expect(find.ancestor(of: bar, matching: find.byType(Opacity)), findsNothing);
    expect(find.ancestor(of: bar, matching: find.byType(MorphLook)), findsNothing);
    await tester.pumpAndSettle();
    expect(bar, findsNothing, reason: 'offstage once out of sight');
  });

  testWidgets("a page's own bar over the bottom left: the bar sinks out of its way, and back", (
    tester,
  ) async {
    await foldedOnTodo(tester);
    final rest = slot(tester);
    final bars = FloatingBars.of(tester.element(bar))!;
    final owner = Object();
    bars.put(owner, Rect.fromLTWH(40, window.height - 80, 313, 48));
    await tester.pump(); // Its owners are told in a microtask: the bar sinks from the next frame.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 8));
    expect(slot(tester).top, inExclusiveRange(rest.top, window.height), reason: 'on its way down');
    expect(find.ancestor(of: bar, matching: find.byType(Opacity)), findsNothing);
    await tester.pumpAndSettle();
    expect(circle, findsNothing, reason: 'below the screen, offstage');
    bars.put(owner, null);
    await tester.pumpAndSettle();
    expect(circle.hitTestable(), findsOneWidget);
    expect(slot(tester), rest);
  });
}
