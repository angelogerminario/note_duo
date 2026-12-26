// Two sides of the page and their toolbars:
// a note's pill and a canvas's bar show on the focused side only;
// an editor whose side loses the focus lets go of the keyboard. A phone, turned either way, and
// a compact window never show two sides.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/shell/tab_drag.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import 'support.dart';

final _notes = {'A.md': '# A\n\nThe left note.', 'B.md': '# B\n\nThe right note.'};

String _canvas(String id) => jsonEncode({
  'nodes': [
    {'id': id, 'type': 'text', 'text': 'Card $id', 'x': 0, 'y': 0, 'width': 200, 'height': 80},
  ],
  'edges': <Object>[],
});

/// Side [index]'s box on screen.
Rect sideRect(WidgetTester tester, int index) =>
    tester.getRect(find.byKey(ValueKey('pane-${workspaceOf(tester).panes[index].id}')));

/// Lets a toolbar bloom in or out.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

/// [first] and [second] open, then [second] split off to the right (focused, where they fit).
Future<void> twoSides(WidgetTester tester, Destination first, Destination second) async {
  tabsOf(tester).open(first);
  tabsOf(tester).open(second, newTab: true);
  tabsOf(tester).splitOff(workspaceOf(tester).activeId);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets("each side's note has its strip; the one left lets the keyboard go", (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: const Size(1100, 800));
    await twoSides(tester, note('A.md'), note('B.md'));
    expect(find.byKey(const Key('tab-strip')), findsNWidgets(2));
    Finder editorIn(int side) => find.descendant(
      of: find.byKey(ValueKey('pane-${workspaceOf(tester).panes[side].id}')),
      matching: find.byType(NoteEditor),
    );

    // Typing on the left: the left side is focused.
    await tester.tap(editorIn(0));
    await settle(tester);
    expect(workspaceOf(tester).focused, 0);
    final strips = find.byType(NoteStrip);
    expect(strips, findsNWidgets(2));
    for (final side in [0, 1]) {
      expect(sideRect(tester, side).contains(tester.getCenter(strips.at(side))), isTrue);
    }

    // Then on the right.
    await tester.tap(editorIn(1));
    await settle(tester);
    expect(workspaceOf(tester).focused, 1);

    // A press on the left side's tabs focuses it: the right editor lets go.
    final right = tester.state<NoteEditorState>(editorIn(1));
    await tester.tap(find.byKey(ValueKey('tab-title-${workspaceOf(tester).panes[0].activeId}')));
    await settle(tester);
    expect(workspaceOf(tester).focused, 0);
    expect(right.hasFocus, isFalse);
    expect(strips, findsNWidgets(2), reason: 'the text of neither side jumped');
    await closeApp(tester);
  });

  testWidgets("a canvas's bar shows on the focused side only", (tester) async {
    final host = await hostWith({'L.canvas': _canvas('l'), 'R.canvas': _canvas('r')});
    await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(1200, 800));
    await twoSides(
      tester,
      CanvasDestination(VaultPath('L.canvas')),
      CanvasDestination(VaultPath('R.canvas')),
    );
    expect(find.byKey(const Key('tab-strip')), findsNWidgets(2));
    final bar = find.byKey(const Key('canvas-toolbar'));
    await settle(tester);
    expect(bar, findsOneWidget);
    expect(sideRect(tester, 1).contains(tester.getCenter(bar)), isTrue);

    // A press on the left side: its bar blooms in, the right one goes.
    final left = sideRect(tester, 0);
    await tester.tapAt(Offset(left.center.dx, left.top + 8));
    await settle(tester);
    expect(workspaceOf(tester).focused, 0);
    expect(bar, findsOneWidget);
    expect(sideRect(tester, 0).contains(tester.getCenter(bar)), isTrue);
    await closeApp(tester);
  });

  testWidgets('a phone turned sideways and a compact window show one side, however wide', (tester) async {
    addTearDown(tester.view.display.reset);
    bool tearsOff() => tester.widget<TabDrag>(find.byType(TabDrag)).controller.enabled;

    // An iPhone in landscape: a regular window, wide enough, but a phone's screen. (The
    // display takes the window's pixel ratio, 2 here.)
    tester.view.display.size = const Size(874, 402) * 2;
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: const Size(1100, 800));
    await twoSides(tester, note('A.md'), note('B.md'));
    expect(find.byKey(const Key('tab-strip')), findsOneWidget);
    expect(tabTitles(tester), ['A', 'B'], reason: "both sides' tabs in one strip");
    expect(tearsOff(), isFalse);

    // The unfolded Duo turned sideways (669): not a phone's screen, but a compact window: the
    // floating ‹ ⋯ (internal 1079), the focused side under them; the bar of screens only on
    // Home (internal 1181).
    tester.view.display.size = const Size(951, 669) * 2;
    tester.view.physicalSize = const Size(669, 951) * 2;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-strip')), findsNothing);
    expect(find.byKey(const Key('screen-bar')), findsNothing);
    expect(find.byKey(const Key('phone-buttons')), findsOneWidget);
    expect(tearsOff(), isFalse);

    // The unfolded Duo (951): two sides.
    tester.view.physicalSize = const Size(951, 669) * 2;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tab-strip')), findsNWidgets(2));
    expect(tearsOff(), isTrue);
    await closeApp(tester);
  });
}
