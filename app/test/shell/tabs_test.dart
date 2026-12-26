// The tab strip on a fake vault: new, close and reopen by button, menu and key; picking tabs
// by number and ctrl-tab; dragging a tab (touch, and the mouse on the Mac); the tabs coming
// back at the next launch.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/shell/app_keys.dart';
import 'package:note_duo/workspace/workspace.dart';

import 'support.dart';

/// A regular window: a phone has no strip (its tabs are the bar's overview, internal 1042).
const _strip = Size(1100, 1200);

void main() {
  final notes = {'A.md': '# A', 'B.md': '# B', 'C.md': '# C'};

  testWidgets('new, close and reopen tabs by button, menu and key', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _strip);
    expect(tabTitles(tester), ['Home']);

    await tester.tap(find.byKey(const ValueKey('home-file-A.md')));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A']);
    await tester.tap(find.byKey(const Key('tab-new')));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A', 'Home']);
    expect(pageTitle(tester), 'Home');

    await press(tester, LogicalKeyboardKey.keyT, meta: true);
    expect(tabTitles(tester), ['A', 'Home', 'Home']);
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    expect(tabTitles(tester), ['A', 'Home']);

    // × on the active tab, then ⇧⌘T brings it back where it was.
    final active = workspaceOf(tester).activeTab.id;
    await tester.tap(find.byKey(ValueKey('tab-close-$active')));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A']);
    await press(tester, LogicalKeyboardKey.keyT, meta: true, shift: true);
    expect(tabTitles(tester), ['A', 'Home']);
    expect(pageTitle(tester), 'Home');

    // A long press on a tab: its menu.
    await tester.longPress(tabAt(tester, 0));
    await tester.pumpAndSettle();
    for (final item in tester.widgetList<MenuAction>(find.byType(MenuAction))) {
      expect(item.icon, isNotNull, reason: item.title);
    }
    expect(find.text(shortcutLabel(AppKeys.closeTab)), findsOneWidget, reason: 'Close Tab says its key');
    await tester.tap(find.text('Close Other Tabs'));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A']);
    await tester.longPress(tabAt(tester, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Tab'));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A', 'Home']);

    // The keys still work after a menu.
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    expect(tabTitles(tester), ['A']);
    await closeApp(tester);
  });

  testWidgets('the × takes a finger anywhere at the tab’s end, as tall as the tab', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _strip);
    tabsOf(tester)
      ..open(note('A.md'))
      ..open(note('B.md'), newTab: true);
    await tester.pumpAndSettle();
    final close = find.byKey(ValueKey('tab-close-${workspaceOf(tester).activeId}'));
    final box = tester.getRect(close), strip = tester.getRect(find.byKey(const Key('tab-strip')));
    expect(box.width, greaterThanOrEqualTo(44));
    expect(box.bottom, strip.bottom);
    expect(box.height, greaterThan(strip.height * 0.8));
    // Its corner, well off the drawn ×.
    await tester.tapAt(box.topLeft + const Offset(3, 3));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A']);
    await closeApp(tester);
  });

  testWidgets('⌘1–9 and ctrl-tab pick tabs; a tap too', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _strip);
    tabsOf(tester)
      ..open(note('A.md'))
      ..open(note('B.md'), newTab: true)
      ..open(note('C.md'), newTab: true);
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A', 'B', 'C']);
    expect(pageTitle(tester), 'C');

    await press(tester, LogicalKeyboardKey.digit1, meta: true);
    expect(pageTitle(tester), 'A');
    await press(tester, LogicalKeyboardKey.digit9, meta: true);
    expect(pageTitle(tester), 'C');
    await press(tester, LogicalKeyboardKey.digit2, meta: true);
    expect(pageTitle(tester), 'B');
    await press(tester, LogicalKeyboardKey.tab, control: true);
    expect(pageTitle(tester), 'C');
    await press(tester, LogicalKeyboardKey.tab, control: true);
    expect(pageTitle(tester), 'A');
    await press(tester, LogicalKeyboardKey.tab, control: true, shift: true);
    expect(pageTitle(tester), 'C');

    await tester.tap(tabAt(tester, 1));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'B');
    await closeApp(tester);
  });

  Future<void> dragTab(WidgetTester tester, int index, double by, PointerDeviceKind kind) async {
    final gesture = await tester.startGesture(tester.getCenter(tabAt(tester, index)), kind: kind);
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(Offset(by / 20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('dragging a tab by touch reorders the strip', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _strip);
    tabsOf(tester)
      ..open(note('A.md'))
      ..open(note('B.md'), newTab: true)
      ..open(note('C.md'), newTab: true);
    await tester.pumpAndSettle();
    // From one tab to the next (the finders are the titles, inside the tabs).
    final pitch = tester.getTopLeft(tabAt(tester, 1)).dx - tester.getTopLeft(tabAt(tester, 0)).dx;

    await dragTab(tester, 0, pitch * 1.2, PointerDeviceKind.touch);
    expect(tabTitles(tester), ['B', 'A', 'C']);
    expect(pageTitle(tester), 'A'); // the dragged tab is the active one
    await dragTab(tester, 2, -pitch * 2.2, PointerDeviceKind.touch);
    expect(tabTitles(tester), ['C', 'B', 'A']);
    expect([for (final t in workspaceOf(tester).tabs) t.destination.title], ['C', 'B', 'A']);
    await closeApp(tester);
  });

  testWidgets('once the strip scrolls, a sideways swipe scrolls it', (tester) async {
    // The narrowest regular window, more tabs than fit.
    final many = [for (final c in 'ABCDEFGHIJKL'.split('')) '$c.md'];
    await pumpNoteDuo(
      tester,
      await hostWith({for (final n in many) n: '# ${n[0]}'}),
      alphaOpen(),
      size: const Size(720, 800),
    );
    final tabs = tabsOf(tester)..open(note(many.first));
    for (final n in many.skip(1)) {
      tabs.open(note(n), newTab: true);
    }
    tabs.activateTab(1);
    await tester.pumpAndSettle();
    ScrollPosition strip() => tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const Key('tab-strip')), matching: find.byType(Scrollable)),
        )
        .position;
    expect(strip().maxScrollExtent, greaterThan(0));
    await dragTab(tester, 0, -120, PointerDeviceKind.touch);
    expect(strip().pixels, greaterThan(0));
    expect([for (final t in workspaceOf(tester).tabs) t.destination.title].take(3), ['A', 'B', 'C']);

    // Activating a tab scrolls it into view (the first is the active one: the last, then it).
    await press(tester, LogicalKeyboardKey.digit9, meta: true);
    expect(strip().pixels, strip().maxScrollExtent);
    await press(tester, LogicalKeyboardKey.digit1, meta: true);
    expect(strip().pixels, 0);
    await closeApp(tester);
  });

  testWidgets('dragging a tab with the mouse reorders the strip', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 800));
    tabsOf(tester)
      ..open(note('A.md'))
      ..open(note('B.md'), newTab: true);
    await tester.pumpAndSettle();
    final pitch = tester.getTopLeft(tabAt(tester, 1)).dx - tester.getTopLeft(tabAt(tester, 0)).dx;
    await dragTab(tester, 1, -pitch * 1.2, PointerDeviceKind.mouse);
    expect(tabTitles(tester), ['B', 'A']);
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('the tabs come back at the next launch', (tester) async {
    final host = await hostWith(notes);
    final store = alphaOpen();
    final workspaces = MemoryWorkspaceStore();
    // Tabs are a wide window's (a phone has none, internal 1183).
    const wide = Size(1100, 800);
    await pumpNoteDuo(tester, host, store, workspaces: workspaces, size: wide);
    tabsOf(tester)
      ..open(note('A.md'))
      ..open(note('B.md'))
      ..open(note('C.md'), newTab: true)
      ..activateTab(1);
    await tester.pumpAndSettle();
    await closeApp(tester);
    expect(workspaces.saved, contains('a'));

    await pumpNoteDuo(tester, host, store, workspaces: workspaces, size: wide);
    expect(tabTitles(tester), ['B', 'C']);
    expect(pageTitle(tester), 'B');
    await tester.tap(find.byKey(const Key('tab-back')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'A');
    await closeApp(tester);
  });
}
