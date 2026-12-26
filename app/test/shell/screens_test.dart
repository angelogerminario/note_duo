// The app's three screens (internal 890, 896, 926–931): Notes, To-do and Calendar picked on the
// bar at the sidebar's bottom, by ⌃1–⌃3 or the palette; each kept as it was while another
// shows; the last one kept on the device; a page opened anywhere brings Notes back. The vault's
// top of the sidebar is every screen's.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/shell/tab_page.dart';
import 'package:note_duo/shell/workspace_screen.dart';

import 'sidebar_corner_test.dart' show safeArea;
import 'support.dart';

Finder nav(String screen) => find.byKey(Key('nav-$screen'));
final bar = find.byKey(const Key('screen-bar'));
final todo = find.byKey(const Key('todo-screen'));
final calendar = find.byKey(const Key('calendar-screen'));

ProviderContainer container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen, skipOffstage: false)));

void main() {
  const notes = {'Plan.md': '# Plan\n\nThe plan.', 'Ideas.md': '# Ideas'};

  testWidgets('the bar picks a screen: its page and its part of the sidebar show; Notes waits as it was', (
    tester,
  ) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      size: const Size(1200, 800),
      preferences: preferences,
    );
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    final page = tester.state(find.byType(TabPage));
    expect(find.byKey(const Key('open-vaults')), findsOneWidget);

    await tester.tap(nav('todo'));
    await tester.pumpAndSettle();
    expect(todo, findsOneWidget);
    expect(find.byKey(const Key('todo-side')), findsOneWidget);
    expect(find.byKey(const Key('sidebar-list')), findsNothing, reason: "Notes' part waits offstage");
    expect(find.byType(TabPage), findsNothing);
    expect(find.byType(TabPage, skipOffstage: false), findsOneWidget);
    expect(find.byKey(const Key('open-vaults')), findsOneWidget, reason: "the vault's top is every screen's");
    expect(preferences.saved?['shell.screen'], 'todo');

    await tester.tap(nav('calendar'));
    await tester.pumpAndSettle();
    expect((todo.evaluate().isEmpty, calendar.evaluate().length), (true, 1));

    await tester.tap(nav('notes'));
    await tester.pumpAndSettle();
    expect(
      identical(tester.state(find.byType(TabPage)), page),
      isTrue,
      reason: 'the same page, not a new one',
    );
    expect(pageTitle(tester), 'Plan');
    expect(preferences.saved?['shell.screen'], 'notes');
  });

  testWidgets('a screen is there at once and takes taps', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    await tester.tap(nav('todo'));
    await tester.pump();
    expect(todo, findsOneWidget);
    expect(find.descendant(of: todo, matching: find.byType(Text)).hitTestable(), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-strip')), findsNothing);
  });

  testWidgets('⌃1–⌃3 go to a screen; a page opened anywhere brings Notes back', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    await press(tester, LogicalKeyboardKey.digit2, control: true);
    expect(todo, findsOneWidget);
    await press(tester, LogicalKeyboardKey.digit3, control: true);
    expect(calendar, findsOneWidget);
    await press(tester, LogicalKeyboardKey.digit1, control: true);
    expect(find.byKey(const Key('tab-strip')), findsOneWidget);

    await press(tester, LogicalKeyboardKey.digit3, control: true);
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(calendar, findsNothing);
    expect(pageTitle(tester), 'Ideas');
  });

  testWidgets('the palette goes to the other screens and leaves the tabs to Notes', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    await press(tester, LogicalKeyboardKey.digit2, control: true);
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    final item = find.byKey(const ValueKey('command:app.screen.calendar'));
    expect(find.byKey(const ValueKey('command:app.screen.todo')), findsNothing, reason: 'the one on show');
    expect(find.byKey(const ValueKey('command:app.closeTab')), findsNothing);
    await tester.scrollUntilVisible(item, 100, scrollable: find.byType(Scrollable).last);
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(calendar, findsOneWidget);
  });

  testWidgets('the app opens on the screen last open on this device', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      size: const Size(1200, 800),
      preferences: MemoryPreferencesStore({'screen': 'calendar'}),
    );
    expect(calendar, findsOneWidget);
    expect(find.byKey(const Key('calendar-side')), findsOneWidget);
  });

  testWidgets('To-do and Calendar have no inspector: its column slides shut, and back open on Notes', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1400, 800));
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pumpAndSettle();
    final column = find.byKey(const ValueKey('inspector-column'), skipOffstage: false);
    final open = tester.getSize(column).width;
    expect(open, greaterThan(100));
    await tester.tap(nav('todo'));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, lessThan(2));
    await tester.tap(nav('notes'));
    await tester.pumpAndSettle();
    expect(tester.getSize(column).width, open);
  });

  testWidgets('a phone: the bar of screens under the page (internal 1079); a pick shows its page', (
    tester,
  ) async {
    const screen = Size(393, 852);
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: screen);
    await safeArea(tester, const EdgeInsets.only(top: 59, bottom: 34));
    expect(find.byKey(const Key('screen-tabs')), findsNothing);
    expect(bar.hitTestable(), findsOneWidget);
    expect(
      tester.getRect(bar).bottom,
      lessThan(screen.height),
      reason: 'on the screen (in the indicator’s band, as iOS’s floating bars)',
    );
    expect(container(tester).read(shellProvider).pageShown, isTrue);

    await tester.tap(nav('todo'));
    await tester.pumpAndSettle();
    expect(todo, findsOneWidget);
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('todo-side')), findsOneWidget);
  });

  testWidgets("a regular window: the bar in the middle of the sidebar column's bottom", (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    final sidebar = tester.getRect(find.byKey(const Key('sidebar')));
    final rect = tester.getRect(bar);
    expect(rect.center.dx, moreOrLessEquals(sidebar.center.dx, epsilon: 0.5));
    expect(find.byKey(const Key('sidebar-corner')), findsNothing, reason: 'no round button beside it');
  });
}
