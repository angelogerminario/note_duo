// Two sides of the page: a tab dragged out of the strip floats and, dropped on the page's right half,
// opens a second side; the divider resizes them; a tab dropped on the other side moves there; a page
// too narrow shows one side, both sides' tabs in its strip (nothing closes), and the two sides come
// back with the room.
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final _notes = {'A.md': '# A', 'B.md': '# B', 'C.md': '# C'};

/// Side [pane]'s tab titles, in order.
List<String> sideTitles(WidgetTester tester, int pane) => [
  for (final t in workspaceOf(tester).panes[pane].tabs) t.destination.title,
];

Finder tabTitle(int id) => find.byKey(ValueKey('tab-title-$id'));

/// Presses the tab [id] and drags it to [to] in small steps, without letting go.
Future<TestGesture> dragTabTo(
  WidgetTester tester,
  int id,
  Offset to, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final from = tester.getCenter(tabTitle(id));
  final gesture = await tester.startGesture(from, kind: kind);
  await tester.pump(const Duration(milliseconds: 50));
  const steps = 24;
  for (var i = 1; i <= steps; i++) {
    await gesture.moveTo(Offset.lerp(from, to, i / steps)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

/// A regular window too narrow for two sides beside the sidebar (a phone shows one side under
/// its bar, both sides' tabs in its overview: internal 1042).
const _narrow = Size(720, 800);

/// Alpha with tabs A and B (B open), in a window [size].
Future<void> twoTabs(WidgetTester tester, {Size size = const Size(1100, 800)}) async {
  await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: size);
  tabsOf(tester).open(note('A.md'));
  tabsOf(tester).open(note('B.md'), newTab: true);
  await tester.pumpAndSettle();
}

/// The page's box (right of the sidebar).
Rect pageRect(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey('pane-0')));

void main() {
  testWidgets('a tab dragged out floats; on the right half it opens a second side', (tester) async {
    await twoTabs(tester);
    final page = pageRect(tester);
    final b = workspaceOf(tester).activeId;

    final gesture = await dragTabTo(tester, b, Offset(page.left + page.width * 0.8, page.center.dy));
    expect(find.byKey(const Key('floating-tab')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('drop-label'))).data, 'Open on the Right');
    await gesture.up();
    await tester.pumpAndSettle();

    final ws = workspaceOf(tester);
    expect(ws.isSplit, isTrue);
    expect(sideTitles(tester, 0), ['A']);
    expect(sideTitles(tester, 1), ['B']);
    expect(ws.focused, 1);
    expect(find.byKey(const Key('tab-strip')), findsNWidgets(2));
    expect(find.byKey(const Key('pane-divider')), findsOneWidget);
    expect(find.byKey(const Key('floating-tab')), findsNothing);
    // Side by side, the halves of the page.
    final left = tester.getRect(find.byKey(ValueKey('pane-${ws.panes[0].id}')));
    final right = tester.getRect(find.byKey(ValueKey('pane-${ws.panes[1].id}')));
    expect(left.width, closeTo(right.width, 2));
    expect(right.left, greaterThan(left.right - 1));
    await closeApp(tester);
  });

  testWidgets('dropped on the left half, the tab opens on the left; in the strip it stays', (tester) async {
    await twoTabs(tester);
    final page = pageRect(tester);
    final b = workspaceOf(tester).activeId;

    // Out and back into its strip: no split, nothing moved.
    final strip = tester.getRect(find.byKey(const Key('tab-strip')));
    var gesture = await dragTabTo(tester, b, Offset(page.center.dx, page.center.dy));
    expect(find.byKey(const Key('floating-tab')), findsOneWidget);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(
        Offset.lerp(Offset(page.center.dx, page.center.dy), tester.getCenter(tabTitle(b)), i / 10)!,
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(strip.contains(tester.getCenter(tabTitle(b))), isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).isSplit, isFalse);
    expect(sideTitles(tester, 0), ['A', 'B']);

    gesture = await dragTabTo(tester, b, Offset(page.left + page.width * 0.2, page.center.dy));
    expect(tester.widget<Text>(find.byKey(const Key('drop-label'))).data, 'Open on the Left');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(sideTitles(tester, 0), ['B']);
    expect(sideTitles(tester, 1), ['A']);
    expect(workspaceOf(tester).focused, 0);
    await closeApp(tester);
  });

  testWidgets('the divider resizes the sides; a double tap on its grip shares evenly', (tester) async {
    await twoTabs(tester);
    tabsOf(tester).splitOff(workspaceOf(tester).activeId);
    await tester.pumpAndSettle();
    final grip = find.byKey(const ValueKey('pane-divider-grip'));
    final ws = workspaceOf(tester);
    double leftWidth() => tester.getRect(find.byKey(ValueKey('pane-${ws.panes[0].id}'))).width;
    final half = leftWidth();
    await tester.drag(grip, const Offset(-40, 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(leftWidth(), closeTo(half - 40, 1), reason: 'the line follows the pointer');
    expect(workspaceOf(tester).split, lessThan(0.5));

    // Let go past the left side's least width (240 times the Size option's scale) but not half
    // of it: it springs back to that width (internal 1168).
    await tester.drag(grip, Offset(200 - leftWidth(), 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    final least = leftWidth();
    expect(least, greaterThanOrEqualTo(240));
    expect(least, greaterThan(200));
    expect(workspaceOf(tester).isSplit, isTrue);
    await tester.drag(grip, const Offset(-100, 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(leftWidth(), least);

    await tester.tap(grip);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(grip);
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).split, 0.5);
    await closeApp(tester);
  });

  testWidgets(
    "the divider dragged to an edge squishes that side and closes it, its tabs joining the other's",
    (tester) async {
      await twoTabs(tester);
      tabsOf(tester).splitOff(workspaceOf(tester).activeId); // [A] | [B]
      await tester.pumpAndSettle();
      final grip = find.byKey(const ValueKey('pane-divider-grip'));
      final ids = [for (final p in workspaceOf(tester).panes) p.id];
      double width(int pane) => tester.getRect(find.byKey(ValueKey('pane-${ids[pane]}'))).width;

      // Held under the least width the side narrows with the pointer; let go near the edge, it closes.
      final from = tester.getCenter(grip), by = width(0) - 60;
      final gesture = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
      for (var i = 1; i <= 20; i++) {
        await gesture.moveTo(from - Offset(by * i / 20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(width(0), closeTo(60, 1), reason: 'squished past its least width');
      expect(workspaceOf(tester).isSplit, isTrue);
      await gesture.up();
      await tester.pumpAndSettle();
      var ws = workspaceOf(tester);
      expect(ws.isSplit, isFalse);
      expect(sideTitles(tester, 0), ['A', 'B']);
      expect(ws.current, note('B.md'), reason: 'the side left keeps its open tab');
      expect(find.byKey(const Key('pane-divider')), findsNothing);

      // The other way: the right side closes, the left's open tab stays open.
      tabsOf(tester).splitOff(ws.activeId); // [A] | [B]
      await tester.pumpAndSettle();
      tabsOf(tester).activate(workspaceOf(tester).panes[0].tabs.single.id);
      await tester.pumpAndSettle();
      await tester.drag(grip, const Offset(2000, 0), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      ws = workspaceOf(tester);
      expect(ws.isSplit, isFalse);
      expect(sideTitles(tester, 0), ['A', 'B']);
      expect(ws.current, note('A.md'));
      await closeApp(tester);
    },
  );

  testWidgets('a tab dropped on the other side moves there; the side it empties closes', (tester) async {
    await twoTabs(tester);
    tabsOf(tester).open(note('C.md'), newTab: true);
    final c = workspaceOf(tester).activeId;
    tabsOf(tester).splitOff(c);
    await tester.pumpAndSettle();
    expect(sideTitles(tester, 0), ['A', 'B']);
    final ws = workspaceOf(tester);
    final left = tester.getRect(find.byKey(ValueKey('pane-${ws.panes[0].id}')));

    // C, the right side's only tab, onto the left side's page.
    final gesture = await dragTabTo(tester, c, Offset(left.center.dx, left.center.dy + 100));
    expect(tester.widget<Text>(find.byKey(const Key('drop-label'))).data, 'Move to This Side');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).isSplit, isFalse);
    expect(sideTitles(tester, 0), ['A', 'B', 'C']);
    expect(workspaceOf(tester).current, note('C.md'));
    expect(find.byKey(const Key('pane-divider')), findsNothing);
    await closeApp(tester);
  });

  testWidgets("a tab dropped in the other side's strip goes where the caret is", (tester) async {
    await twoTabs(tester);
    tabsOf(tester).open(note('C.md'), newTab: true);
    tabsOf(tester).splitOff(workspaceOf(tester).activeId);
    await tester.pumpAndSettle();
    final a = workspaceOf(tester).panes[0].tabs.first.id;
    final c = workspaceOf(tester).panes[1].tabs.single.id;

    // A, out of the left strip and down, then up into the right strip before C.
    final cLeft = tester.getRect(tabTitle(c)).left - 4;
    final gesture = await dragTabTo(tester, a, Offset(cLeft, tester.getCenter(tabTitle(c)).dy + 120));
    for (var i = 1; i <= 8; i++) {
      await gesture.moveBy(const Offset(0, -15));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byKey(const Key('drop-label')), findsNothing, reason: 'a caret, no label');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(sideTitles(tester, 0), ['B']);
    expect(sideTitles(tester, 1), ['A', 'C']);
    await closeApp(tester);
  });

  testWidgets('a press in a side focuses it: its open tab and bar take the stronger tint', (tester) async {
    await twoTabs(tester);
    tabsOf(tester).splitOff(workspaceOf(tester).activeId);
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).focused, 1);
    List<Color> bars() => [
      for (final e in find.byKey(const Key('page-bar')).evaluate()..toList()) (e.widget as ColoredBox).color,
    ];
    final before = bars();
    expect(before[0], isNot(before[1]));

    // A press on the left side's page (not a tab) focuses it.
    final ws = workspaceOf(tester);
    final left = tester.getRect(find.byKey(ValueKey('pane-${ws.panes[0].id}')));
    await tester.tapAt(Offset(left.center.dx, left.bottom - 40));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).focused, 0);
    expect(workspaceOf(tester).current, note('A.md'));
    expect(bars(), [before[1], before[0]]);
    await closeApp(tester);
  });

  testWidgets('a tab menu splits and moves between the sides', (tester) async {
    await twoTabs(tester);
    final b = workspaceOf(tester).activeId;
    await tester.longPress(tabTitle(b));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Split Right'));
    await tester.pumpAndSettle();
    expect(sideTitles(tester, 1), ['B']);
    await tester.longPress(tabTitle(b));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to Left Side'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).isSplit, isFalse);
    expect(sideTitles(tester, 0), ['A', 'B']);
    await closeApp(tester);
  });

  testWidgets("too narrow for two: one strip holds both sides' tabs; the sides come back with the room", (
    tester,
  ) async {
    await twoTabs(tester);
    tabsOf(tester).splitOff(workspaceOf(tester).activeId);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-strip')), findsNWidgets(2));

    // Folded: one strip, the left side's tabs then the right's; the focused side's tab open.
    tester.view.physicalSize = _narrow * 2;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-strip')), findsOneWidget);
    expect(tabTitles(tester), ['A', 'B']);
    expect(workspaceOf(tester).current, note('B.md'));
    expect(find.byKey(const Key('pane-divider')), findsNothing);

    // A tap on A shows it (its side focused); nothing closed, still two sides underneath.
    final a = workspaceOf(tester).panes[0].tabs.single.id;
    await tester.tap(tabTitle(a));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).focused, 0);
    expect(workspaceOf(tester).current, note('A.md'));
    expect(workspaceOf(tester).isSplit, isTrue);

    // Dragged down, a tab doesn't float here.
    final gesture = await dragTabTo(tester, a, tester.getCenter(tabTitle(a)) + const Offset(0, 200));
    expect(find.byKey(const Key('floating-tab')), findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).isSplit, isTrue);

    // Unfolded: the two sides as they were, A focused on the left.
    tester.view.physicalSize = const Size(1100, 800) * 2;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-strip')), findsNWidgets(2));
    expect(sideTitles(tester, 0), ['A']);
    expect(sideTitles(tester, 1), ['B']);
    expect(workspaceOf(tester).focused, 0);
    await closeApp(tester);
  });

  testWidgets('in the one strip, a tab moved past where the sides meet changes side', (tester) async {
    await twoTabs(tester);
    tabsOf(tester).open(note('C.md'), newTab: true);
    tabsOf(tester).splitOff(workspaceOf(tester).activeId);
    await tester.pumpAndSettle();
    tester.view.physicalSize = _narrow * 2;
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['A', 'B', 'C']);

    // C (the right side's only tab) to the front: the left side takes it, the right closes.
    final c = workspaceOf(tester).panes[1].tabs.single.id;
    final strip = tester.getRect(find.byKey(const Key('tab-strip')));
    final gesture = await dragTabTo(
      tester,
      c,
      Offset(strip.left + 8, tester.getCenter(tabTitle(c)).dy),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tabTitles(tester), ['C', 'A', 'B']);
    expect(workspaceOf(tester).isSplit, isFalse);
    expect(workspaceOf(tester).current, note('C.md'));
    await closeApp(tester);
  });
}
