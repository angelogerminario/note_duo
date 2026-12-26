// Reading a PDF (docs/formats/PDF.md): the pen's button and Done, the whole page and the zoom,
// the keys, find in it, the strip and the side panel with its pages and contents, the page
// kept, and a locked one's password. PDFium is faked.
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/pdf/pdf_board.dart';
import 'package:note_duo/pdf/pdf_painter.dart';
import 'package:note_duo/pdf/pdf_strip.dart';
import 'package:note_duo/services/services.dart' show MemoryPreferencesStore, devicePreferencesProvider;
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/surface/toolbar_edge.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../canvas/board_bar_test.dart' show key;
import '../layout_rules.dart';
import '../shell/support.dart';
import 'fake_pdf.dart';
import 'pdf_view_test.dart' show openPdf, pick, unlockPdf;

const wide = Size(1300, 900);

FakePdfSource book([int pages = 9]) => FakePdfSource(pages: List.filled(pages, (420.0, 595.0)))
  ..lines = const [
    (title: 'Introduction', depth: 0, page: 0, top: 0),
    (title: 'Streets', depth: 0, page: 2, top: 40),
    (title: 'Trees', depth: 1, page: 4, top: 0),
  ]
  ..words = const {
    'shade': [
      (3, [50, 100, 90, 112]),
      (3, [50, 300, 90, 312]),
      (6, [50, 100, 90, 112]),
    ],
  };

/// The page in view: by a phone's name, in a wide page's bar.
String note(WidgetTester tester) {
  final number = find.byKey(const Key('page-number'));
  if (number.evaluate().isEmpty) return tester.widget<Text>(find.byKey(const Key('page-note'))).data!;
  final text = find.descendant(of: number, matching: find.byType(Text));
  return tester.widget<Text>(text).textSpan!.toPlainText();
}

/// Where page [page] is drawn on the view.
Rect pageOnView(WidgetTester tester, int page) {
  final painter = tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((p) => p.painter)
      .whereType<PdfPainter>()
      .single;
  final r = painter.layout.pages[page], view = painter.viewport;
  return Rect.fromPoints(view.toScreen(r.topLeft), view.toScreen(r.bottomRight));
}

/// [finder] on the PDF's view.
Rect viewRect(WidgetTester tester, Finder finder) =>
    tester.getRect(finder).shift(-tester.getTopLeft(find.byType(PdfBoard)));

void main() {
  testWidgets('it opens to read: the pen’s button brings the tools, Done puts them away', (tester) async {
    await openPdf(tester);
    expect(find.byKey(const Key('pdf-toolbar')), findsNothing);
    expectOnScreen(tester, find.byKey(const Key('pdf-write')));
    await pick(tester, 'pdf-write');
    await tester.pumpAndSettle();
    expectOnScreen(tester, find.byKey(const Key('pdf-done')));
    expect(find.byKey(const Key('pdf-write')).hitTestable(), findsNothing);
    await pick(tester, 'pdf-done');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-toolbar')), findsNothing);
    expect(find.byKey(const Key('pdf-write')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a wide window shows the page whole; the zoom’s buttons and keys', (tester) async {
    await openPdf(tester, pages: book(), size: wide);
    String zoom() => tester
        .widget<Text>(find.descendant(of: find.byKey(const Key('zoom-fit')), matching: find.byType(Text)))
        .data!;
    expect(zoom(), 'Fit');
    await pick(tester, 'zoom-in');
    await tester.pumpAndSettle();
    expect(zoom(), endsWith('%'));
    await pick(tester, 'zoom-fit');
    await tester.pumpAndSettle();
    expect(zoom(), 'Fit');
    await pick(tester, 'zoom-in');
    await tester.pumpAndSettle();
    expect(zoom(), endsWith('%'));
    await key(LogicalKeyboardKey.digit0, meta: true);
    await tester.pumpAndSettle();
    expect(zoom(), 'Fit');
    await key(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(note(tester), '2 of 9');
    expect(zoom(), 'Fit');
    await key(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(note(tester), '9 of 9');
    await key(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(note(tester), '1 of 9');
    await pick(tester, 'pdf-write');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-reading-bar')), findsNothing, reason: 'the tools take its place');
    await pick(tester, 'pdf-done');
    await tester.pumpAndSettle();
    expect(zoom(), 'Fit', reason: 'the page stayed as the tools came');
    // The window gets smaller: the page is whole still.
    tester.view.physicalSize = const Size(1100, 700) * 2;
    await tester.pumpAndSettle();
    expect(zoom(), 'Fit');
    await closeApp(tester);
  });

  testWidgets('a phone: a tap puts the bars away and brings them back; Find', (tester) async {
    await openPdf(tester, pages: book());
    final top = find.byKey(const Key('phone-more')), write = find.byKey(const Key('pdf-write'));
    Future<void> tapPage() async {
      await tester.tapAt(tester.getCenter(find.byType(PdfBoard)));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    await tapPage();
    expect(top.hitTestable(), findsNothing);
    expect(write.hitTestable(), findsNothing);
    await tapPage();
    expect(top.hitTestable(), findsOneWidget);
    expect(write.hitTestable(), findsOneWidget);
    await pick(tester, 'pdf-find');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('page-find')).hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a phone’s row: every button on the screen, clear of the page’s top and of each other', (
    tester,
  ) async {
    for (final size in [const Size(393, 852), const Size(340, 700), const Size(461, 669)]) {
      await openPdf(tester, pages: book(), size: size);
      final row = [
        for (final k in ['pdf-pages', 'pdf-find', 'pdf-share', 'pdf-write']) find.byKey(Key(k)),
      ];
      for (final (i, button) in row.indexed) {
        expectOnScreen(tester, button);
        expect(button.hitTestable(), findsOneWidget);
        expectClear(tester, button, find.byKey(const Key('phone-more')));
        if (i > 0) expectClear(tester, button, row[i - 1]);
      }
      expect(pageOnView(tester, 0).top, greaterThan(tester.getRect(row.last).bottom));
      await closeApp(tester);
    }
  });

  testWidgets('the bar’s page number: typed, and a step on and back', (tester) async {
    await openPdf(tester, pages: book(), size: wide);
    await pick(tester, 'page-previous');
    await tester.pumpAndSettle();
    expect(note(tester), '1 of 9', reason: 'no page before');
    await pick(tester, 'page-next');
    await tester.pumpAndSettle();
    expect(note(tester), '2 of 9');
    await pick(tester, 'page-previous');
    await tester.pumpAndSettle();
    expect(note(tester), '1 of 9');
    Future<void> type(String number) async {
      await pick(tester, 'page-number');
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('page-field')), number);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
    }

    await type('6');
    expect(note(tester), '6 of 9');
    await key(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(note(tester), '7 of 9', reason: 'the keys are the page’s again');
    await type('99');
    expect(note(tester), '9 of 9');
    await pick(tester, 'page-number');
    await tester.pumpAndSettle();
    await key(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(note(tester), '9 of 9');
    await closeApp(tester);
  });

  testWidgets('the tools stand at the edge chosen for canvases, clear of the panel', (tester) async {
    for (final size in [wide, const Size(760, 900)]) {
      for (final edge in ToolbarEdge.values) {
        await openPdf(tester, pages: book(), size: size);
        final container = ProviderScope.containerOf(tester.element(find.byType(PdfBoard)));
        await container.read(devicePreferencesProvider.notifier).set(ToolbarEdge.preference, edge);
        await pick(tester, 'pdf-write');
        await tester.pumpAndSettle();
        final bar = find.byKey(const Key('pdf-toolbar')), view = tester.getRect(find.byType(PdfBoard));
        expectOnScreen(tester, bar);
        final r = tester.getRect(bar),
            gaps = {
              ToolbarEdge.bottom: view.bottom - r.bottom,
              ToolbarEdge.top: r.top - view.top,
              ToolbarEdge.left: r.left - view.left,
              ToolbarEdge.right: view.right - r.right,
            };
        expect(gaps[edge], gaps.values.reduce(math.min));
        await pick(tester, 'pdf-tool-pen');
        await tester.pumpAndSettle();
        final color = find.byKey(const Key('ink-color-1'));
        expectOnScreen(tester, color);
        expectClear(tester, bar, color);
        await closeApp(tester);
      }
    }
  });

  testWidgets('the strip: a page tapped shows, its light slides there and stays on the page read', (
    tester,
  ) async {
    await openPdf(tester, pages: book(), size: wide);
    final strip = find.byKey(const Key('pdf-strip'));
    expect(
      tester.getRect(strip).left,
      greaterThanOrEqualTo(pageOnView(tester, 0).right),
      reason: 'on the desk',
    );
    expectClear(tester, strip, find.byKey(const Key('pdf-reading-bar')));
    Finder small(int page) => find.descendant(of: strip, matching: find.byKey(ValueKey('pdf-page-$page')));
    final view = tester.widget<PdfPages>(find.byType(PdfPages));
    expect(view.columns, 1);
    Rect light() => tester.state<PdfPagesState>(find.byType(PdfPages)).litOnView!;
    Rect tile(int page) => tester.getRect(small(page)).shift(-tester.getTopLeft(find.byType(PdfPages)));
    void expectLit(int page) {
      expect(light().top, closeTo(tile(page).top, 1));
      expect(light().height, closeTo(tile(page).height, 1));
    }

    expectLit(1);
    await tester.tap(small(3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(light().top, inExclusiveRange(tile(1).top, tile(3).top), reason: 'on its way');
    await tester.pumpAndSettle();
    expect(note(tester), '3 of 9');
    expectLit(3);
    await key(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(small(9), findsOneWidget, reason: 'the strip follows');
    expectLit(9);
    await closeApp(tester);
  });

  testWidgets('the strip goes where the page needs the room, and moves down for the find’s box', (
    tester,
  ) async {
    await openPdf(tester, pages: book(), size: wide);
    final strip = find.byKey(const Key('pdf-strip'));
    expect(strip, findsOneWidget);
    await key(LogicalKeyboardKey.keyF, meta: true);
    await tester.pumpAndSettle();
    expectClear(tester, strip, find.byKey(const Key('page-find')));
    await pick(tester, 'page-find-done');
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await pick(tester, 'zoom-in');
      await tester.pumpAndSettle();
    }
    expect(strip, findsNothing);
    await pick(tester, 'zoom-fit');
    await tester.pumpAndSettle();
    expect(strip, findsOneWidget, reason: 'room again');
    await closeApp(tester);
  });

  testWidgets('a side column that slides: the page keeps its size and the middle in every frame', (
    tester,
  ) async {
    await openPdf(tester, pages: book(), size: wide);
    final whole = pageOnView(tester, 0).size;
    final container = ProviderScope.containerOf(tester.element(find.byType(PdfBoard)));
    for (final shown in [true, false]) {
      container.read(shellProvider.notifier).setInspectorShown(shown);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final page = pageOnView(tester, 0), view = tester.getSize(find.byType(PdfBoard));
        expect(page.width, closeTo(whole.width, 0.5));
        expect(page.center.dx, closeTo(view.width / 2, 0.5), reason: 'frame $i');
      }
    }
    await closeApp(tester);
  });

  testWidgets('the bar: in the page’s middle, all of it at hand, clear of the page and the bar of screens', (
    tester,
  ) async {
    for (final size in [wide, const Size(820, 900), const Size(720, 900)]) {
      await openPdf(tester, pages: book(), size: size);
      final bar = find.byKey(const Key('pdf-reading-bar'));
      for (final shown in [true, false]) {
        expectOnScreen(tester, bar);
        for (final k in ['zoom-out', 'zoom-in', 'pdf-write']) {
          expect(find.byKey(Key(k)).hitTestable(), findsOneWidget, reason: '$k at $size');
        }
        expect(pageOnView(tester, 0).bottom, lessThanOrEqualTo(viewRect(tester, bar).top));
        // At rest it is a circle at the left of its place.
        final screens = tester.getRect(find.byKey(const Key('screen-bar')));
        final rest = shown ? screens : screens.topLeft & Size.square(screens.height);
        expect(tester.getRect(bar).overlaps(rest), isFalse, reason: '$size, sidebar $shown');
        if (size == wide) {
          expect(
            viewRect(tester, bar).center.dx,
            closeTo(tester.getSize(find.byType(PdfBoard)).width / 2, 1),
          );
        }
        if (shown) {
          await pick(tester, 'toggle-sidebar');
          await tester.pumpAndSettle();
        }
      }
      await closeApp(tester);
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}));

  testWidgets('the side panel: contents and small pages', (tester) async {
    await openPdf(tester, pages: book(), size: wide);
    final container = ProviderScope.containerOf(tester.element(find.byType(PdfBoard)));
    container.read(shellProvider.notifier).setInspectorShown(true);
    await tester.pumpAndSettle();
    final panel = find.byKey(const Key('pdf-panel'));
    expect(find.byKey(const Key('pdf-strip')), findsNothing, reason: 'the pages once');
    await tester.tap(find.text('Trees'));
    await tester.pumpAndSettle();
    expect(note(tester), '5 of 9');
    await key(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pages'));
    await tester.pumpAndSettle();
    await tester.drag(find.descendant(of: panel, matching: find.byType(ListView)), const Offset(0, 2000));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: panel, matching: find.byKey(const ValueKey('pdf-page-2'))));
    await tester.pumpAndSettle();
    expect(note(tester), '2 of 9');
    await closeApp(tester);
  });

  testWidgets('a PDF without contents has only its pages in the panel', (tester) async {
    await openPdf(tester, size: wide);
    final container = ProviderScope.containerOf(tester.element(find.byType(PdfBoard)));
    container.read(shellProvider.notifier).setInspectorShown(true);
    await tester.pumpAndSettle();
    expect(find.text('Contents'), findsNothing);
    expect(find.text('Pages'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a phone’s Pages: a chapter, a small page, a number typed; each shows its page', (
    tester,
  ) async {
    await openPdf(tester, pages: book());
    Future<void> pages() async {
      await pick(tester, 'pdf-pages');
      await tester.pumpAndSettle();
    }

    await pages();
    await pick(tester, 'pdf-sheet-contents');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Streets'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-panel')), findsNothing, reason: 'the sheet closes');
    expect(note(tester), '3 of 9');
    await pages();
    await tester.tap(find.byKey(const ValueKey('pdf-page-2')));
    await tester.pumpAndSettle();
    expect(note(tester), '2 of 9');
    await pages();
    await tester.enterText(find.byKey(const Key('pdf-page-field')), '7');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(note(tester), '7 of 9');
    // ⋯ leaves out what the row has.
    await pick(tester, 'phone-more');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('more-menu-find')), findsNothing);
    expect(find.byKey(const Key('title-menu-share')), findsNothing);
    expect(find.byKey(const Key('title-menu-trash')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a phone’s Pages of a PDF without contents has no tabs', (tester) async {
    await openPdf(tester);
    await pick(tester, 'pdf-pages');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-panel')), findsOneWidget);
    expect(find.byKey(const Key('pdf-sheet-contents')), findsNothing);
    await closeApp(tester);
  });

  for (final phone in [true, false]) {
    testWidgets('find looks through every page and steps between the matches (${phone ? 'phone' : 'wide'})', (
      tester,
    ) async {
      await openPdf(tester, pages: book(), size: phone ? const Size(590, 1200) : wide);
      await key(LogicalKeyboardKey.keyF, meta: true);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('page-find-field')), 'shade');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('1 of 3'), findsOneWidget);
      expect(find.byKey(const Key('page-find-more')), findsNothing, reason: 'nothing to replace in');
      expect(note(tester), '4 of 9');
      for (final (i, page) in ['4 of 9', '7 of 9'].indexed) {
        await pick(tester, 'page-find-next');
        await tester.pumpAndSettle();
        expect(note(tester), page);
        final (at, y) = [(3, 306.0), (6, 106.0)][i];
        final sheet = pageOnView(tester, at);
        final bar = viewRect(tester, find.byKey(Key(phone ? 'page-find' : 'pdf-reading-bar')));
        final match = sheet.top + y * sheet.height / 595;
        expect(match, closeTo(bar.top / 2, 90), reason: 'in the middle of what is free');
      }
      await tester.enterText(find.byKey(const Key('page-find-field')), 'nothing');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(note(tester), '7 of 9');
      await closeApp(tester);
    });
  }

  testWidgets('the page is kept: in its tab, and for the next time it is opened', (tester) async {
    final kept = MemoryPreferencesStore();
    await openPdf(tester, pages: book(), size: wide, preferences: kept);
    await key(LogicalKeyboardKey.end);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    tabsOf(tester).open(NoteDestination(VaultPath('Ideas.md')));
    await tester.pumpAndSettle();
    tabsOf(tester).goBack();
    await tester.pumpAndSettle();
    expect(note(tester), '9 of 9');
    await closeApp(tester);
    await openPdf(tester, pages: book(), size: wide, preferences: kept);
    expect(note(tester), '9 of 9');
    await closeApp(tester);
  });

  testWidgets(
    'a phone shows the page across, with the desk at both sides; so it does unfolded and in its tab',
    (tester) async {
      await openPdf(tester, pages: book(), size: const Size(393, 852));
      void across() {
        final view = tester.getSize(find.byType(PdfBoard)), page = pageOnView(tester, 0);
        expect(page.left, greaterThan(0));
        expect(page.left, lessThan(view.width / 20));
        expect(page.center.dx, moreOrLessEquals(view.width / 2, epsilon: 0.5));
      }

      across();
      tester.view.physicalSize = const Size(590, 852) * 2;
      await tester.pumpAndSettle();
      across();
      await tester.pump(const Duration(seconds: 1));
      tabsOf(
        tester,
      ).open(NoteDestination(VaultPath('Ideas.md')), from: FileDestination(VaultPath('Paper.pdf')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(393, 852) * 2;
      await tester.pumpAndSettle();
      tabsOf(tester).goBack();
      await tester.pumpAndSettle();
      across();
      await closeApp(tester);
    },
  );

  testWidgets('a page left whole is whole in its tab after the window changed', (tester) async {
    await openPdf(tester, pages: book(), size: wide);
    await key(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    tabsOf(tester).open(NoteDestination(VaultPath('Ideas.md')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1100, 700) * 2;
    await tester.pumpAndSettle();
    tabsOf(tester).goBack();
    await tester.pumpAndSettle();
    expect(note(tester), '2 of 9');
    expect(
      find.descendant(of: find.byKey(const Key('zoom-fit')), matching: find.text('Fit')),
      findsOneWidget,
    );
    await closeApp(tester);
  });

  testWidgets('a locked PDF asks for its password, says a wrong one, and shows to read', (tester) async {
    await openPdf(tester, pages: book()..writable = false, password: 'shade');
    expect(note(tester), '1 of 9 · Read Only');
    await closeApp(tester);
  });

  testWidgets('a wrong password is said', (tester) async {
    final host = await hostWith({'Ideas.md': '# Ideas'});
    await host.files['a']!.write('Paper.pdf', Uint8List(4));
    await pumpNoteDuo(tester, host, alphaOpen(), pdf: FakePdfEngine(book(), password: 'shade'));
    tabsOf(tester).open(FileDestination(VaultPath('Paper.pdf')));
    await tester.pumpAndSettle();
    await unlockPdf(tester, 'light');
    expect(find.text('Wrong password'), findsOneWidget);
    await unlockPdf(tester, 'shade');
    expect(find.byType(PdfBoard), findsOneWidget);
    await closeApp(tester);
  });
}
