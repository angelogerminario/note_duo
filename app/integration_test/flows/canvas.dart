// The board's pen panel on the simulator (with `--dart-define=SHOTS=true`, a picture of each step:
// `SHOT:<name>`): the panel with its preview, colors and width slider; the picker; the hex field typed
// in, the panel over the keyboard. The toolbar on each edge: upright on a side, its panel and ⚙ menu
// inward; dragged to the top. Paper: pages around the cards, their paper, colour and orientation,
// zoomed out to 10 %; ⚙ › Convert to Endless… after its warning (never back to paper); an endless
// board's grid. A canvas in memory (mock cards only), in the widget tests' harness.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/surface/paper_limits.dart' show paperLeastZoom;
import 'package:note_duo/workspace/workspace.dart';

import '../../test/canvas/board_bar_test.dart' show docOf, map, openMap, path;
import '../../test/shell/support.dart';
import '../support.dart';

/// The map's cards on lined pages around them (what ⚙ › Paper made of it before, internal 592),
/// opened on the real screen (iOS shows no frame of another size).
Future<CanvasBoardState> _openPaperMap(WidgetTester t) async {
  final doc = CanvasDoc.decode(map);
  final text = doc.withPaper(CanvasPaper.around(doc.contentBounds).withStyle(PaperStyle.lined)).encode();
  await pumpNoteDuo(t, await hostWith({'Map.canvas': text}), alphaOpen());
  t.view
    ..resetPhysicalSize()
    ..resetDevicePixelRatio();
  await t.pumpAndSettle();
  tabsOf(t).open(CanvasDestination(path));
  await t.pumpAndSettle();
  return t.state<CanvasBoardState>(find.byType(CanvasBoard));
}

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Whether the screen is a phone's: its bar stays at the bottom, its settings in ⋯ (internal 1187).
bool _phone(WidgetTester t) => find.byKey(const Key('phone-more')).evaluate().isNotEmpty;

/// The canvas's settings: the bar's ⚙, or a phone's ⋯ › Canvas Settings.
Future<void> _settings(WidgetTester t) async {
  if (_phone(t)) await _tap(t, 'phone-more');
  await _tap(t, 'canvas-settings');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the pen’s panel: types, colors, width, a custom color', (t) async {
    final s = await openMap(t);
    // The real screen: iOS shows no frame of another size (the harness sets its own).
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    await t.pumpAndSettle();
    await _tap(t, 'canvas-tool-pen');
    await _tap(t, 'canvas-tool-pen');
    expect(find.byKey(const Key('ink-type-pen')), findsOneWidget);
    await shot(t, 'pen-panel');

    final slider = t.getRect(find.byKey(const Key('ink-width')));
    await t.tapAt(slider.centerLeft + Offset(slider.width * 0.7, 0));
    await _tap(t, 'ink-color-4');
    await shot(t, 'pen-panel-wide-green');

    await _tap(t, 'ink-color-add');
    final shades = t.getRect(find.byKey(const Key('color-pad-shades')));
    await t.tapAt(shades.topRight + Offset(-shades.width * 0.2, shades.height * 0.3));
    await t.pump();
    expect(s.board.styleOf(CanvasTool.pen).color?.rgb, isNotNull);
    await shot(t, 'pen-picker');

    await _tap(t, 'ink-hex');
    await t.enterText(find.byKey(const Key('ink-hex')), '#3366CC');
    await _tap(t, 'ink-hex');
    expect(s.board.styleOf(CanvasTool.pen).color, CanvasColor.hex(0x3366CC));
    await shot(t, 'pen-picker-typing');

    await _tap(t, 'ink-picker-back');
    expect(find.byKey(const Key('ink-color-#3366CC')), findsOneWidget);
    await shot(t, 'pen-panel-custom');

    await _tap(t, 'canvas-tool-marker');
    await _tap(t, 'canvas-tool-marker');
    await shot(t, 'marker-panel');
  });

  testWidgets('the toolbar on any edge: the ⚙, a side, a drag (a phone’s stays at the bottom)', (t) async {
    await openMap(t);
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    await t.pumpAndSettle();
    if (_phone(t)) {
      final bar = find.byKey(const Key('canvas-toolbar')), before = t.getRect(bar);
      final size = t.view.physicalSize / t.view.devicePixelRatio;
      final drag = await t.startGesture(t.getCenter(find.byKey(const Key('canvas-tool-select'))));
      for (var i = 1; i <= 10; i++) {
        await drag.moveTo(Offset(size.width / 2, size.height * 0.5 - i * size.height * 0.035));
        await t.pump(const Duration(milliseconds: 30));
      }
      await drag.up();
      await t.pumpAndSettle();
      expect(t.getRect(bar), before, reason: 'a phone’s bar stays at the bottom');
      await shot(t, 'bar-phone');
      await _settings(t);
      expect(find.byKey(const Key('canvas-toolbar-position')), findsNothing);
      await shot(t, 'bar-phone-settings');
      return;
    }
    await _settings(t);
    await _tap(t, 'canvas-toolbar-position');
    await shot(t, 'bar-position-menu');
    await _tap(t, 'canvas-toolbar-left');
    await t.pumpAndSettle();
    final bar = t.getRect(find.byKey(const Key('canvas-toolbar')));
    expect(bar.height, greaterThan(bar.width));
    await shot(t, 'bar-left');
    await _tap(t, 'canvas-tool-pen');
    await _tap(t, 'canvas-tool-pen');
    await shot(t, 'bar-left-pen');
    await _tap(t, 'canvas-tool-pen');
    await _settings(t);
    await shot(t, 'bar-left-menu');
    await t.tapAt(t.getCenter(find.byKey(const Key('canvas-toolbar'))) + const Offset(200, 0));
    await t.pumpAndSettle();

    final size = t.view.physicalSize / t.view.devicePixelRatio;
    final drag = await t.startGesture(t.getCenter(find.byKey(const Key('canvas-tool-select'))));
    for (var i = 1; i <= 10; i++) {
      await drag.moveTo(Offset(size.width / 2, size.height * 0.5 - i * size.height * 0.035));
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.pump(const Duration(milliseconds: 400));
    await shot(t, 'bar-dragged');
    await drag.up();
    await t.pumpAndSettle();
    await shot(t, 'bar-top');
    await _settings(t);
    await _tap(t, 'canvas-toolbar-position');
    await _tap(t, 'canvas-toolbar-bottom');
    await t.pumpAndSettle();
    await shot(t, 'bar-bottom');
  });

  testWidgets('paper: pages around the cards, their paper, colour and orientation, zoomed out; to endless', (
    t,
  ) async {
    final s = await _openPaperMap(t);
    expect(docOf(s).paper?.style, PaperStyle.lined);
    await shot(t, 'paper-lined');
    await _settings(t);
    await shot(t, 'settings-paper');
    await t.tapAt(const Offset(20, 300)); // closes it
    await t.pumpAndSettle();
    await _settings(t);
    await _tap(t, 'canvas-paper-color');
    await shot(t, 'paper-color-menu');
    await _tap(t, 'canvas-tone-dark');
    await t.pumpAndSettle();
    await shot(t, 'paper-dark');
    await _settings(t);
    await _tap(t, 'canvas-paper-style');
    await _tap(t, 'canvas-style-grid');
    await _settings(t);
    await _tap(t, 'canvas-paper-color');
    await _tap(t, 'canvas-tone-cream');
    await t.pumpAndSettle();
    expect((docOf(s).paper?.style, docOf(s).paper?.tone), (PaperStyle.grid, PaperTone.cream));
    await shot(t, 'paper-cream-grid');

    // It scrolls as a notebook: a fling glides on and stops at the last page's bottom; ink
    // drawn off the page's edge is cut there.
    final board = t.getRect(find.byType(CanvasBoard));
    for (var i = 0; i < 4; i++) {
      await t.flingFrom(board.center, const Offset(0, -300), 4000);
      await t.pumpAndSettle();
    }
    final paper = docOf(s).paper!, v = s.viewport;
    final bottom = (paper.frame.bottom) * v.scale + v.offset.dy;
    expect(bottom, inInclusiveRange(s.boardSize.height - 80, s.boardSize.height), reason: 'held at the end');
    await shot(t, 'paper-end');
    await t.flingFrom(board.center, const Offset(0, 300), 3000);
    await t.pumpAndSettle();
    await _tap(t, 'canvas-tool-pen');
    final edge = v.toScreen(Offset(paper.left + paper.width, 0)).dx + board.left;
    final y = board.top + board.height * 0.45;
    final pen = await t.startGesture(Offset(edge - 120, y));
    for (var i = 1; i <= 12; i++) {
      await pen.moveTo(Offset(edge - 120 + 13.0 * i, y + 2.0 * i));
      await t.pump(const Duration(milliseconds: 16));
    }
    await pen.up();
    await t.pumpAndSettle();
    final drawn = docOf(s).nodes.lastWhere((n) => n.isInk);
    final cut = drawn.ink!.placement(drawn.frame).strokeToCanvas(drawn.ink!.strokes.last);
    expect(cut.bounds!.right, lessThanOrEqualTo(paper.left + paper.width + 4), reason: 'cut at the edge');
    await shot(t, 'paper-ink-cut');
    await _tap(t, 'canvas-tool-select');
    await _settings(t);
    await _tap(t, 'canvas-page-size');
    await _tap(t, 'canvas-landscape');
    await t.pumpAndSettle();
    expect(docOf(s).paper?.isLandscape, isTrue);
    await shot(t, 'paper-landscape');

    // Two fingers pinched in: down to 10 %, a column of small pages.
    final centre = board.center;
    for (var round = 0; round < 3; round++) {
      final a = await t.startGesture(centre - const Offset(150, 0));
      final b = await t.startGesture(centre + const Offset(150, 0));
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(12, 0));
        await b.moveBy(const Offset(-12, 0));
        await t.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await t.pumpAndSettle();
    }
    expect(v.scale, closeTo(paperLeastZoom, 1e-6), reason: 'held at 10 %');
    await shot(t, 'paper-zoomed-out');

    await _settings(t);
    await _tap(t, 'canvas-kind-endless');
    expect(find.byKey(const Key('canvas-endless-dialog')), findsOneWidget);
    await shot(t, 'paper-to-endless');
    await _tap(t, 'canvas-endless-confirm');
    expect(docOf(s).paper, isNull);
    await _settings(t);
    expect(find.byKey(const Key('canvas-kind-paper')), findsNothing, reason: 'no way back to paper');
    await shot(t, 'settings-endless');
    await _tap(t, 'canvas-background');
    await _tap(t, 'canvas-grid-lines');
    await t.pumpAndSettle();
    expect(docOf(s).paper, isNull);
    await shot(t, 'endless-grid');
    await _settings(t);
    await _tap(t, 'canvas-background');
    await _tap(t, 'canvas-grid-dots');
  });
}
