// The pen's panel: the types with the line each draws, the width as a slider, a ＋ that opens a
// picker (shades over hues, a hex field) and the custom colors remembered on this device.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/ink/color_dot.dart';
import 'package:note_duo/ink/ink_preview.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/services/device_preferences.dart';

import 'board_bar_test.dart' show openMap;
import 'card_editing_view_test.dart' show keyboard;

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600)); // the morph
}

/// The board, with the pen's panel open.
Future<CanvasBoardState> _openPen(WidgetTester tester) async {
  final s = await openMap(tester);
  await _tap(tester, 'canvas-tool-pen');
  await _tap(tester, 'canvas-tool-pen');
  expect(find.byKey(const Key('canvas-ink-panel')), findsOneWidget);
  return s;
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CanvasBoard)));

List<String> _custom(WidgetTester tester) => _container(tester).read(customColorsPreference.provider);

void main() {
  group('widths', () {
    test('a slider position gives a width to half a point, finer at the thin end', () {
      expect(widthAt(penWidths, 0), penWidths.min);
      expect(widthAt(penWidths, 1), penWidths.max);
      expect(widthAt(penWidths, sliderAt(penWidths, defaultPenStyle.width)), defaultPenStyle.width);
      expect(widthAt(markerWidths, sliderAt(markerWidths, 16)), 16);
      expect(widthAt(penWidths, 0.3) * 2 % 1, 0, reason: 'half points');
      // The first tenth of the track covers 1 % of the range.
      expect(widthAt(penWidths, 0.1) - penWidths.min, lessThan(0.2));
      expect(sliderAt(penWidths, 100), 1);
    });
  });

  group('hex', () {
    test('spelled with or without #, six digits or three; anything else is none', () {
      expect(parseHex('#3366CC'), 0x3366CC);
      expect(parseHex('3366cc'), 0x3366CC);
      expect(parseHex('#36C'), 0x3366CC);
      expect(parseHex('#3366C'), isNull);
      expect(parseHex('#GG0000'), isNull);
      expect(hexOf(const Color(0x803366CC)), '#3366CC');
    });
  });

  testWidgets('each type’s tile shows its line in its style; the slider sets the width', (tester) async {
    final s = await _openPen(tester);
    InkSample sample(String type) => tester.widget<InkSample>(
      find.descendant(of: find.byKey(Key('ink-type-$type')), matching: find.byType(InkSample)),
    );
    expect((sample('pen').style.width, sample('brush').style.width), (3, 8));
    expect(find.text('3 pt'), findsOneWidget);
    final slider = tester.getRect(find.byKey(const Key('ink-width')));
    await tester.tapAt(slider.centerLeft + const Offset(1, 0));
    await tester.pump();
    expect(s.board.styleOf(CanvasTool.pen).width, penWidths.min);
    expect(find.text('0.5 pt'), findsOneWidget);
    expect((sample('pen').style.width, sample('brush').style.width), (0.5, 8), reason: 'its own line');
    await tester.tapAt(slider.center);
    await tester.pump();
    final middle = s.board.styleOf(CanvasTool.pen).width;
    expect(middle, inInclusiveRange(2, 5), reason: 'the middle is a thin pen: squared');
    expect(middle * 2 % 1, 0);
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
  });

  test('a line shows as wide as it is while there is room, then every step still shows', () {
    double shown(double width) => InkSample.shownWidth(InkTool.marker, width, 32);
    expect((shown(4), shown(16)), (4, 16));
    expect(shown(markerWidths.max), 32);
    for (var w = markerWidths.min; w < markerWidths.max; w++) {
      expect(shown(w + 1), greaterThan(shown(w)));
    }
  });

  testWidgets('＋ opens the picker: the color applies as it moves, remembered when the finger lifts', (
    tester,
  ) async {
    final s = await _openPen(tester);
    await _tap(tester, 'ink-color-add');
    expect(find.byKey(const Key('ink-picker')), findsOneWidget);
    expect(find.byKey(const Key('ink-options')), findsNothing);

    // A hue, then the square's bright corner: the pure hue.
    final hues = tester.getRect(find.byKey(const Key('color-pad-hues')));
    await tester.tapAt(Offset(hues.left + hues.width / 3, hues.center.dy)); // 120°: green
    await tester.pump();
    final hue = s.board.styleOf(CanvasTool.pen).color!;
    expect(_custom(tester), [hue.raw], reason: 'a tap is a pick: remembered as it lifts');
    final shades = tester.getRect(find.byKey(const Key('color-pad-shades')));
    final drag = await tester.startGesture(shades.topRight + const Offset(-1, 1));
    await tester.pump();
    final first = s.board.styleOf(CanvasTool.pen).color!;
    expect(first.rgb! >> 8 & 0xFF, greaterThan(0xF0), reason: 'green, bright');
    expect(_custom(tester), [hue.raw], reason: 'not while the finger is down');
    await drag.moveTo(shades.center);
    await tester.pump();
    final second = s.board.styleOf(CanvasTool.pen).color!;
    expect(second, isNot(first), reason: 'it applies as it moves');
    await drag.up();
    await tester.pump();
    expect(_custom(tester), [second.raw]);
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, second.raw);

    // Refined: the color a moment before is replaced, not kept.
    await tester.tapAt(shades.bottomLeft + const Offset(20, -20));
    await tester.pump();
    final third = s.board.styleOf(CanvasTool.pen).color!;
    expect(_custom(tester), [third.raw]);

    await _tap(tester, 'ink-picker-back');
    expect(find.byKey(const Key('ink-options')), findsOneWidget);
    final button = tester.widget<InkColorButton>(find.byKey(Key('ink-color-${third.raw}')));
    expect(button.picked, isTrue, reason: 'the custom row shows it, picked');
  });

  testWidgets('a hex typed applies; the board’s keys are off meanwhile; Esc closes the panel', (
    tester,
  ) async {
    final s = await _openPen(tester);
    await _tap(tester, 'ink-color-add');
    await tester.tap(find.byKey(const Key('ink-hex')));
    await tester.pump();
    expect(s.board.typing, isTrue);
    keyboard(tester, 300);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(
      tester.getRect(find.byKey(const Key('canvas-toolbar'))).bottom,
      lessThanOrEqualTo(screen - 300),
      reason: 'the bar and its panel rise over the keyboard',
    );

    await tester.enterText(find.byKey(const Key('ink-hex')), '#3366CC');
    await tester.pump();
    expect(s.board.styleOf(CanvasTool.pen).color, CanvasColor.hex(0x3366CC));
    expect(_custom(tester), ['#3366CC']);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(s.board.tool, CanvasTool.pen, reason: 'E typed in the field, not the eraser');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('canvas-ink-panel')), findsNothing);
    expect((s.board.tool, s.board.typing), (CanvasTool.pen, false));
  });

  testWidgets('the hex field’s copy-and-paste bar builds (the app’s localizations)', (tester) async {
    await _openPen(tester);
    await _tap(tester, 'ink-color-add');
    await tester.tap(find.byKey(const Key('ink-hex')));
    await tester.pump();
    tester.state<EditableTextState>(find.byType(EditableText)).showToolbar();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.textContaining(RegExp('select all', caseSensitive: false)), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.android}));

  testWidgets('custom colors picked before show after the six; a tap picks one', (tester) async {
    final s = await openMap(tester);
    await _container(
      tester,
    ).read(devicePreferencesProvider.notifier).set(customColorsPreference, ['#112233', '#445566']);
    await _tap(tester, 'canvas-tool-pen');
    await _tap(tester, 'canvas-tool-pen');
    final add = tester.getRect(find.byKey(const Key('ink-color-add')));
    final first = tester.getRect(find.byKey(const Key('ink-color-#112233')));
    expect(first.top, greaterThan(add.top), reason: 'a row of their own under the six and ＋');
    await _tap(tester, 'ink-color-#445566');
    expect(s.board.styleOf(CanvasTool.pen).color, const CanvasColor('#445566'));
  });

  testWidgets('the pen\'s types: each keeps its own width; the Pen button takes the type\'s icon', (
    tester,
  ) async {
    final s = await _openPen(tester);
    expect(find.byKey(const Key('ink-kinds')), findsOneWidget);
    for (final type in penTypes) {
      expect(find.byKey(Key('ink-type-${type.name}')), findsOneWidget);
    }
    await _tap(tester, 'ink-type-brush');
    expect(s.board.penType, InkTool.brush);
    expect(s.board.inkOf(CanvasTool.pen), InkTool.brush);
    expect(s.board.styleOf(CanvasTool.pen).width, 8, reason: "the brush's own width");
    expect(
      find.descendant(
        of: find.byKey(const Key('canvas-tool-pen')),
        matching: find.byIcon(FLucideIcons.brush),
      ),
      findsOneWidget,
      reason: "the Pen button shows its type's icon",
    );
    s.board.setStyle(CanvasTool.pen, (color: null, width: 30));
    await _tap(tester, 'ink-type-pen');
    expect(s.board.styleOf(CanvasTool.pen).width, defaultPenStyle.width);
    await _tap(tester, 'ink-type-brush');
    expect(s.board.styleOf(CanvasTool.pen).width, 30);
    // The pencil's sample draws through its grain.
    await _tap(tester, 'ink-type-pencil');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('Shapes: its own panel with the kinds, drawn as a fineliner', (tester) async {
    final s = await openMap(tester);
    await _tap(tester, 'canvas-tool-shapes');
    expect(s.board.tool, CanvasTool.shapes);
    expect(s.board.inkOf(CanvasTool.shapes), InkTool.fineliner);
    await _tap(tester, 'canvas-tool-shapes');
    expect(find.byKey(const Key('canvas-ink-panel')), findsOneWidget);
    for (final shape in InkShape.values) {
      expect(find.byKey(Key('ink-shape-${shape.name}')), findsOneWidget);
    }
    await _tap(tester, 'ink-shape-ellipse');
    expect(s.board.shape, InkShape.ellipse);
    expect(s.board.styleOf(CanvasTool.shapes), defaultShapeStyle);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets("the highlighter's panel has no kinds and reaches 100 pt", (tester) async {
    final s = await openMap(tester);
    await _tap(tester, 'canvas-tool-marker');
    await _tap(tester, 'canvas-tool-marker');
    expect(find.byKey(const Key('ink-kinds')), findsNothing);
    expect(find.byType(InkSample), findsOneWidget, reason: 'its line alone');
    final slider = tester.getRect(find.byKey(const Key('ink-width')));
    await tester.tapAt(slider.centerRight - const Offset(1, 0));
    await tester.pump();
    expect(s.board.styleOf(CanvasTool.marker).width, markerWidths.max);
    expect(markerWidths.max, 100);
    await tester.pump(const Duration(milliseconds: 300));
  });
}
