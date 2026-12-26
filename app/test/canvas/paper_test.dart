// Paper canvases (CANVAS.md §4 "Paper"), on a fake vault: New Paper makes a lined A4 one, opened across its
// first page; its settings (a phone's ⋯ › Canvas Settings) turn pages into an endless canvas after a warning
// (one undo step), never back; it sets the page size (custom in millimetres), the orientation, the paper (an
// image of the vault too) and its colour; pages are added as cards reach the last one; an endless canvas's
// background is kept on this device; an embed shows the pages.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/board/dot_grid.dart';
import 'package:note_duo/ink/canvas_palette.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/surface/paper_limits.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_bar_test.dart' show docOf, key, openMap;
import 'canvas_embed_test.dart' show openDoc;

final _path = VaultPath('Paper.canvas');

String _paperText({int cards = 0}) => CanvasDoc(
  nodes: [
    for (var i = 0; i < cards; i++)
      CanvasNode(id: 'c$i', content: TextContent('Card $i'), frame: CanvasRect(40, 60 + i * 120.0, 200, 80)),
  ],
  paper: CanvasPaper(id: 'p', style: PaperStyle.lined),
).encode();

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Future<CanvasBoardState> _openPaper(WidgetTester tester, {int cards = 0}) async {
  final host = await hostWith({'Paper.canvas': _paperText(cards: cards)});
  await host.files['a']!.createFolder('Pages');
  await host.files['a']!.write('Pages/Page.png', _png);
  await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(590, 1200));
  tabsOf(tester).open(CanvasDestination(_path));
  await tester.pumpAndSettle();
  return tester.state<CanvasBoardState>(find.byType(CanvasBoard));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700)); // the menu, a glide
}

/// Opens the canvas's settings (a phone's: ⋯ › Canvas Settings, internal 1201).
Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('phone-more')));
  await _settle(tester);
  await tester.tap(find.byKey(const Key('canvas-settings')));
  await _settle(tester);
}

/// Opens the settings and taps through [keys] (a submenu, then its item).
Future<void> _settings(WidgetTester tester, List<String> keys) async {
  await _openSettings(tester);
  for (final k in keys) {
    await tester.tap(find.byKey(Key(k)));
    await _settle(tester);
  }
}

CanvasPaper _paper(CanvasBoardState s) => docOf(s).paper!;

Color? _pageColor(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(
    find
        .descendant(of: find.byKey(const ValueKey('paper-page-0')), matching: find.byType(DecoratedBox))
        .first,
  );
  return (box.decoration as BoxDecoration).color;
}

Iterable<DotGrid> _grids(WidgetTester tester) =>
    tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((p) => p.painter).whereType<DotGrid>();

void main() {
  testWidgets('New Paper on Home makes a lined A4 paper canvas, opened across its first page', (
    tester,
  ) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas\n'}),
      alphaOpen(),
      size: const Size(590, 1200),
    );
    tabsOf(tester).goHome();
    await tester.pumpAndSettle();
    await newFromHome(tester, 'paper');

    final doc = CanvasDoc.decode(await sessionOf(tester).vault.readText(_path));
    final paper = doc.paper!;
    expect((paper.size, paper.style, paper.tone, paper.count), (PaperSize.a4, PaperStyle.lined, null, 1));
    expect(paper.rule, 7, reason: 'real ruled paper');
    expect(doc.nodes, isEmpty);

    final page = tester.getRect(find.byKey(const ValueKey('paper-page-0')));
    final board = tester.getRect(find.byType(CanvasBoard));
    expect(page.left, closeTo(board.left + paperEdge, 1), reason: 'across the board');
    expect(page.right, closeTo(board.right - paperEdge, 1));
    expect(_grids(tester), isEmpty, reason: 'no dots around the pages');
  });

  testWidgets('⚙ › Convert to Endless… after a warning, one undo step; endless has no way back', (
    tester,
  ) async {
    final s = await _openPaper(tester, cards: 2);
    final frames = [for (final n in docOf(s).nodes) n.frame];
    await _settings(tester, ['canvas-kind-endless']);
    expect(find.byKey(const Key('canvas-endless-dialog')), findsOneWidget);
    expect(find.textContaining('can’t undo this later'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(find.byKey(const Key('canvas-endless-dialog')), findsNothing);
    expect(docOf(s).paper, isNotNull, reason: 'Cancel keeps the pages');

    await _settings(tester, ['canvas-kind-endless']);
    await tester.tap(find.byKey(const Key('canvas-endless-confirm')));
    await _settle(tester);
    expect(docOf(s).paper, isNull);
    expect([for (final n in docOf(s).nodes) n.frame], frames, reason: 'the cards stay where they are');
    expect(find.byKey(const ValueKey('paper-page-0')), findsNothing);

    await key(LogicalKeyboardKey.keyZ, meta: true);
    await tester.pump();
    expect(docOf(s).paper, isNotNull, reason: 'one undo step');
    await key(LogicalKeyboardKey.keyZ, meta: true, shift: true);
    await tester.pump();
    expect(docOf(s).paper, isNull);

    await _openSettings(tester);
    expect(find.byKey(const Key('canvas-background')), findsOneWidget);
    expect(find.byKey(const Key('canvas-kind-paper')), findsNothing, reason: 'no way to paper');
    expect(find.byKey(const Key('canvas-kind-endless')), findsNothing);
  });

  testWidgets('paper is white in dark mode, its ink dark; Automatic follows the app', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await _openPaper(tester);
    BuildContext onPage() => tester.element(find.byKey(const ValueKey('paper-page-0')));
    expect(_pageColor(tester), CanvasPalette.white, reason: 'no colour in the file');
    expect(CanvasPalette.of(onPage()).ink(null).computeLuminance(), lessThan(0.2));
    await _settings(tester, ['canvas-paper-color', 'canvas-tone-auto']);
    expect(_pageColor(tester)!.computeLuminance(), lessThan(0.1));
    expect(CanvasPalette.of(onPage()).ink(null).computeLuminance(), greaterThan(0.5));
  });

  testWidgets('⚙: page size (custom in millimetres), orientation, paper and its colour', (tester) async {
    final s = await _openPaper(tester);
    await _settings(tester, ['canvas-page-size', 'canvas-size-letter']);
    expect((_paper(s).size, _paper(s).width, _paper(s).height), (PaperSize.letter, 612, 792));
    await _settings(tester, ['canvas-page-size', 'canvas-landscape']);
    expect((_paper(s).width, _paper(s).height, _paper(s).isLandscape), (792, 612, true));
    await tester.pumpAndSettle(); // the glide
    final board = tester.getRect(find.byType(CanvasBoard));
    final page = tester.getRect(find.byKey(const ValueKey('paper-page-0')));
    expect(page.left, closeTo(board.left + paperEdge, 1), reason: 'the wider page across the board again');
    expect(page.right, closeTo(board.right - paperEdge, 1));

    await _settings(tester, ['canvas-page-size', 'canvas-size-custom']);
    expect(find.byKey(const Key('page-size-dialog')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('page-width')), '100');
    await tester.enterText(find.byKey(const Key('page-height')), '150');
    await tester.pump();
    await tester.tap(find.byKey(const Key('page-size-confirm')));
    await tester.pumpAndSettle();
    expect((_paper(s).size, _paper(s).width, _paper(s).height), (PaperSize.custom, 283, 425));

    await _settings(tester, ['canvas-paper-style', 'canvas-style-grid']);
    expect(_paper(s).style, PaperStyle.grid);

    await _settings(tester, ['canvas-paper-color', 'canvas-tone-cream']);
    expect(_paper(s).tone, PaperTone.cream);
    expect(_pageColor(tester), CanvasPalette.cream);
    await _settings(tester, ['canvas-paper-color', 'canvas-tone-dark']);
    expect(_pageColor(tester)!.computeLuminance(), lessThan(0.1), reason: 'a dark page');
    await _settings(tester, ['canvas-paper-color', 'canvas-tone-auto']);
    expect(_paper(s).tone, PaperTone.auto);
    expect(_pageColor(tester)!.computeLuminance(), greaterThan(0.8), reason: 'the light app’s page');
    await _settings(tester, ['canvas-paper-color', 'canvas-tone-white']);
    expect(_pageColor(tester), CanvasPalette.white);

    final text = await sessionOf(tester).vault.readText(_path);
    expect(CanvasDoc.decode(text).paper!.style, PaperStyle.grid, reason: 'saved');
  });

  testWidgets('Paper › Image… shows an image of the vault as the pages', (tester) async {
    final s = await _openPaper(tester);
    await _settings(tester, ['canvas-paper-style', 'canvas-style-image']);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('image-picker:Pages/Page.png')));
    await tester.pumpAndSettle();
    expect((_paper(s).style, _paper(s).image), (PaperStyle.image, 'Pages/Page.png'));
  });

  testWidgets('a page is added as a card reaches the last one, in the same undo step', (tester) async {
    final s = await _openPaper(tester);
    final document = s.widget.document;
    expect(_paper(s).count, 1);
    document.apply(
      (d) => d.add(CanvasNode(content: const TextContent('x'), frame: const CanvasRect(40, 700, 200, 80))),
    );
    await tester.pump();
    expect(_paper(s).count, 2, reason: 'one empty page after it');
    document.undo();
    await tester.pump();
    expect(_paper(s).count, 1);
    expect(docOf(s).nodes, isEmpty);
  });

  testWidgets('⚙ › Background: dots, a grid or none on endless canvases, kept on this device', (
    tester,
  ) async {
    final s = await openMap(tester);
    expect(_grids(tester).single.lines, isFalse);
    await _settings(tester, ['canvas-background', 'canvas-grid-lines']);
    expect(_grids(tester).single.lines, isTrue);
    final prefs = ProviderScope.containerOf(
      tester.element(find.byType(CanvasBoard)),
    ).read(devicePreferencesProvider);
    expect(prefs.value?.get(BoardGrid.preference), BoardGrid.lines);
    await _settings(tester, ['canvas-background', 'canvas-grid-none']);
    expect(_grids(tester), isEmpty);
    expect(docOf(s).paper, isNull, reason: 'not in the file');
    expect(find.byKey(const Key('canvas-page-size')), findsNothing);
  });

  testWidgets('a paper canvas embedded in a note shows its pages', (tester) async {
    await openDoc(tester, '![[Map.canvas]]', canvas: _paperText(cards: 1));
    final embed = find.byKey(const ValueKey('canvas-embed-Map.canvas'));
    expect(find.descendant(of: embed, matching: find.byKey(const ValueKey('paper-page-0'))), findsOneWidget);
    expect(find.descendant(of: embed, matching: find.text('Card 0', findRichText: true)), findsOneWidget);
  });
}
