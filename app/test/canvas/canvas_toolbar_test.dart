// The board's toolbar on the note toolbar's parts: the picked tool
// lit, the picked pen with a "›"; tapped again, its panel over the bar, and tapped once more
// the panel closes; another tool or a touch on the board closes it too. A selection's
// buttons are a page of the bar, in place of the tools.
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/design/design.dart' show ToolbarButton, ToolbarPill;
import 'package:note_duo/editor/view/phone_toolbar.dart';
import 'package:note_duo/ink/color_dot.dart';
import 'package:note_duo/ink/ink_tool.dart';

import 'board_bar_test.dart' show at, openMap;

ToolbarButton _button(WidgetTester tester, String key) => tester.widget<ToolbarButton>(find.byKey(Key(key)));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600)); // the morph
}

final _panel = find.byKey(const Key('canvas-ink-panel'));

void main() {
  testWidgets('the picked pen has a ›; tapped again its panel opens, once more it closes', (tester) async {
    final s = await openMap(tester);
    expect(
      find.descendant(of: find.byKey(const Key('canvas-toolbar')), matching: find.byType(ToolbarPill)),
      findsNothing,
    );
    expect(tester.widget(find.byKey(const Key('canvas-toolbar'))), isA<ToolbarPill>());
    expect(
      (_button(tester, 'canvas-tool-select').lit, _button(tester, 'canvas-tool-pen').opens),
      (true, false),
    );

    await _tap(tester, 'canvas-tool-pen');
    expect(s.board.tool, CanvasTool.pen);
    expect((_button(tester, 'canvas-tool-pen').lit, _button(tester, 'canvas-tool-pen').opens), (true, true));
    expect(_button(tester, 'canvas-tool-select').lit, isFalse);
    expect(_panel, findsNothing, reason: 'picking the pen draws; its panel waits for a second tap');

    await _tap(tester, 'canvas-tool-pen');
    expect(s.board.styling, CanvasTool.pen);
    expect(_panel, findsOneWidget);
    await _tap(tester, 'ink-color-2');
    expect(s.board.styleOf(CanvasTool.pen).color, CanvasColor.preset(2));
    expect(_panel, findsOneWidget, reason: 'a pick keeps it open, for the width');
    expect(tester.widget<InkColorButton>(find.byKey(const Key('ink-color-2'))).picked, isTrue);

    await _tap(tester, 'canvas-tool-pen');
    expect(s.board.styling, isNull);
    expect(_panel, findsNothing, reason: 'the pen tapped again closes it');
    expect(s.board.tool, CanvasTool.pen, reason: 'still the pen');
  });

  testWidgets('another tool, or a touch on the board, closes the panel', (tester) async {
    final s = await openMap(tester);
    await _tap(tester, 'canvas-tool-marker');
    await _tap(tester, 'canvas-tool-marker');
    expect(s.board.styling, CanvasTool.marker);
    await _tap(tester, 'canvas-tool-eraser');
    expect((s.board.tool, s.board.styling), (CanvasTool.eraser, null));
    expect(_panel, findsNothing);

    await _tap(tester, 'canvas-tool-pen');
    await _tap(tester, 'canvas-tool-pen');
    expect(_panel, findsOneWidget);
    await tester.tapAt(at(tester, 200, 400));
    await tester.pump();
    expect(s.board.styling, isNull);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_panel, findsNothing);
  });

  testWidgets('a selection’s buttons take the tools’ place in the bar; ‹ or the board brings them back', (
    tester,
  ) async {
    final s = await openMap(tester);
    final page = find.byKey(const Key('canvas-selection-bar'));
    final bar = find.byKey(const Key('canvas-toolbar'));
    expect(page, findsNothing);
    await tester.tapAt(at(tester, 100, 40));
    await tester.pump();
    expect(s.board.selection.nodes, {'a'});
    expect(
      find.descendant(of: bar, matching: page),
      findsOneWidget,
      reason: 'in the toolbar, not a bar of its own',
    );
    expect(find.byType(ToolbarPill), findsOneWidget);
    expect(_button(tester, 'canvas-edit').label, 'Edit');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('canvas-tool-pen')), findsNothing, reason: 'the tools have gone');

    await _tap(tester, 'canvas-selection-back');
    expect(s.board.selection.isEmpty, isTrue);
    expect(page, findsNothing);
    expect(find.byKey(const Key('canvas-tool-pen')), findsOneWidget);

    await tester.tapAt(at(tester, 100, 40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tapAt(at(tester, 200, 400));
    await tester.pump();
    expect(s.board.selection.isEmpty, isTrue);
    expect(page, findsOneWidget, reason: 'it fades away first');
    await tester.pump(const Duration(milliseconds: 600));
    expect(page, findsNothing);
    expect(find.byKey(const Key('canvas-tool-pen')), findsOneWidget);
  });

  testWidgets('a drawing tool picked (its key) selects none: the tools show', (tester) async {
    final s = await openMap(tester);
    await tester.tapAt(at(tester, 100, 40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    s.commands.selectTool(CanvasTool.pen);
    await tester.pump(const Duration(milliseconds: 600));
    expect(s.board.selection.isEmpty, isTrue);
    expect(_button(tester, 'canvas-tool-pen').lit, isTrue);
  });

  testWidgets('a card being edited lifts the bar over the note’s toolbar', (tester) async {
    final s = await openMap(tester);
    final low = tester.getRect(find.byKey(const Key('canvas-toolbar'))).bottom;
    s.edit('a');
    await tester.pump();
    await tester.pump(); // the note's pill measures the board first
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('canvas-done')), findsOneWidget);
    final lifted = tester.getRect(find.byKey(const Key('canvas-toolbar'))).bottom;
    final note = tester.getRect(find.byType(PhoneToolbar));
    expect(note.top - lifted, closeTo(8, 1), reason: '8 pt over the note’s toolbar');
    expect(low, greaterThan(note.top), reason: 'it was under it');
    await tester.tap(find.byKey(const Key('canvas-done')));
    await tester.pump();
    expect(s.board.editing, isNull, reason: 'Done is in reach');
    await tester.pump(const Duration(milliseconds: 600));
  });
}
