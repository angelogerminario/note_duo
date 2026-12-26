// A PDF on its page, to write on (docs/formats/PDF.md), on a fake vault with PDFium faked: the
// pen draws on the page and the stroke is saved a moment later; undo; the eraser; the lasso
// selects a stroke to recolor and delete; a PDF that can't be written on shows no toolbar; a phone's
// floating top and bar, the folded Duo's rail.
import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FBuildContext;
import 'package:json_canvas/json_canvas.dart' show InkTool;
import 'package:note_duo/pdf/pdf_board.dart';
import 'package:note_duo/pdf/pdf_document.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/platform/vertical_bar.dart';
import 'package:note_duo/services/services.dart' show MemoryPreferencesStore, vaultConfigProvider;
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../canvas/board_bar_test.dart' show key;
import '../git_ui/fake_sync.dart' show FakeSync, state;
import '../layout_rules.dart';
import '../shell/sidebar_corner_test.dart' show safeArea;
import '../shell/support.dart';
import 'fake_pdf.dart';

/// The folded Duo's camera in its corner: a page's tools go up that edge.
final class _TrailingCamera implements VerticalBar {
  @override
  Future<void> allow(bool allowed) async {}
  @override
  Stream<CameraPlace> camera() =>
      Stream.value(const CameraPlace(CameraEdge.trailing, EdgeInsets.fromLTRB(2, 26, 84, 930)));
}

late FakePdfSource source;

Future<PdfDocument> openPdf(
  WidgetTester tester, {
  bool writable = true,
  FakePdfSource? pages,
  String? password,
  MemoryPreferencesStore? preferences,
  FakeSync? sync,
  Size size = const Size(590, 1200),
  List<Override> overrides = const [],
}) async {
  source = pages ?? FakePdfSource(writable: writable);
  final host = await hostWith({'Ideas.md': '# Ideas'});
  await host.files['a']!.write('Paper.pdf', utf8.encode('%PDF-1.7'));
  await pumpNoteDuo(
    tester,
    host,
    alphaOpen(),
    sync: sync,
    pdf: FakePdfEngine(source, password: password),
    preferences: preferences,
    size: size,
    overrides: [
      fileViewsProvider.overrideWithValue(const FileViews(canOpen: false, canShare: true)),
      ...overrides,
    ],
  );
  tabsOf(tester).open(FileDestination(VaultPath('Paper.pdf')));
  await tester.pumpAndSettle();
  if (password != null) await unlockPdf(tester, password);
  return tester.widget<PdfBoard>(find.byType(PdfBoard)).document;
}

/// Types [password] on a locked PDF's card.
Future<void> unlockPdf(WidgetTester tester, String password) async {
  await tester.enterText(find.byKey(const Key('pdf-password')), password);
  await tester.tap(find.byKey(const Key('pdf-password-open')));
  await tester.pumpAndSettle();
}

/// A point on the view, [x] and [y] as fractions of it.
Offset at(WidgetTester tester, double x, double y) {
  final r = tester.getRect(find.byType(PdfBoard));
  return Offset(r.left + r.width * x, r.top + r.height * y);
}

/// A mouse drag along [points].
Future<void> drag(WidgetTester tester, List<Offset> points) async {
  final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await g.down(points.first, timeStamp: Duration.zero);
  for (final (i, p) in points.skip(1).indexed) {
    await g.moveTo(p, timeStamp: Duration(milliseconds: 8 * (i + 1)));
  }
  await g.up(timeStamp: Duration(milliseconds: 8 * points.length + 8));
  await tester.pump();
}

List<Offset> line(Offset from, Offset to, [int steps = 12]) => [
  for (var i = 0; i <= steps; i++) Offset.lerp(from, to, i / steps)!,
];

Future<void> pick(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('the pen draws on the page, saved a moment later; undo takes it away, saved too', (
    tester,
  ) async {
    final document = await openPdf(tester);
    await pick(tester, 'pdf-write');
    await drag(tester, line(at(tester, 0.3, 0.3), at(tester, 0.7, 0.3)));
    final drawn = document.inkOn(0)!.single;
    expect(drawn.id, startsWith('nd-'));
    expect(drawn.stroke.tool, InkTool.pen);
    expect(source.saves, isEmpty, reason: 'not before the save delay');

    await tester.pump(PdfDocument.saveDelay + const Duration(milliseconds: 100));
    await tester.pump();
    expect(source.ink[0]!.map((s) => s.id), [drawn.id]);

    await pick(tester, 'pdf-undo');
    expect(document.inkOn(0), isEmpty);
    await tester.pump(PdfDocument.saveDelay + const Duration(milliseconds: 100));
    await tester.pump();
    expect(source.saves.last[0]!.remove, {drawn.id});
    await key(LogicalKeyboardKey.keyZ, meta: true, shift: true);
    await tester.pump();
    expect(document.inkOn(0), [drawn]);
    await closeApp(tester);
  });

  testWidgets('ink that can’t be saved is said on the page; Try Again saves it', (tester) async {
    final document = await openPdf(tester);
    await pick(tester, 'pdf-write');
    source.failSave = const VaultIoError('errno 5');
    await drag(tester, line(at(tester, 0.3, 0.3), at(tester, 0.7, 0.3)));
    await tester.pump(PdfDocument.saveDelay + const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('Couldn’t save the ink'), findsOneWidget);
    expectOnScreen(tester, find.byKey(const Key('save-problem-banner')));
    await pick(tester, 'save-try-again');
    await tester.pump();
    expect(find.byKey(const Key('save-problem-banner')), findsNothing);
    expect(source.ink[0], document.inkOn(0));
    await closeApp(tester);
  });

  testWidgets('the Eraser cuts a stroke it crosses in two, each part a stroke of its own', (tester) async {
    final document = await openPdf(tester);
    await pick(tester, 'pdf-write');
    await drag(tester, line(at(tester, 0.3, 0.3), at(tester, 0.7, 0.3)));
    await drag(tester, line(at(tester, 0.3, 0.5), at(tester, 0.7, 0.5)));
    final [top, bottom] = document.inkOn(0)!;
    await pick(tester, 'pdf-tool-eraser');
    await drag(tester, line(at(tester, 0.5, 0.25), at(tester, 0.5, 0.35)));
    final ink = document.inkOn(0)!;
    expect(ink, hasLength(3));
    expect(ink.map((s) => s.id), isNot(contains(top.id)));
    expect(ink.map((s) => s.id), contains(bottom.id));
    expect({for (final s in ink) s.argb}, {top.argb}, reason: 'the parts keep the color');
    await pick(tester, 'pdf-undo');
    expect(document.inkOn(0)!.map((s) => s.id), [top.id, bottom.id]);
    await closeApp(tester);
  });

  testWidgets('the Object Eraser takes a stroke it touches away', (tester) async {
    final document = await openPdf(tester);
    await pick(tester, 'pdf-write');
    await drag(tester, line(at(tester, 0.3, 0.3), at(tester, 0.7, 0.3)));
    await drag(tester, line(at(tester, 0.3, 0.5), at(tester, 0.7, 0.5)));
    expect(document.inkOn(0), hasLength(2));
    await pick(tester, 'pdf-tool-eraser');
    await pick(tester, 'pdf-tool-eraser');
    await tester.pumpAndSettle();
    await pick(tester, 'eraser-stroke');
    await drag(tester, line(at(tester, 0.5, 0.25), at(tester, 0.5, 0.35)));
    expect(document.inkOn(0), hasLength(1));
    await pick(tester, 'pdf-undo');
    expect(document.inkOn(0), hasLength(2));
    await closeApp(tester);
  });

  testWidgets('the lasso selects a stroke: recolored, then deleted', (tester) async {
    final document = await openPdf(tester);
    await pick(tester, 'pdf-write');
    await drag(tester, line(at(tester, 0.4, 0.3), at(tester, 0.6, 0.3)));
    await drag(tester, line(at(tester, 0.4, 0.6), at(tester, 0.6, 0.6)));
    final [top, _] = document.inkOn(0)!;
    await pick(tester, 'pdf-tool-lasso');
    await drag(tester, [
      at(tester, 0.3, 0.2),
      at(tester, 0.7, 0.2),
      at(tester, 0.7, 0.4),
      at(tester, 0.3, 0.4),
      at(tester, 0.3, 0.2),
    ]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-delete')), findsOneWidget);
    expect(find.byKey(const Key('pdf-undo')), findsOneWidget, reason: 'Undo stays at the end');

    await pick(tester, 'pdf-color');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pdf-color-1')));
    await tester.pumpAndSettle();
    final recolored = document.inkOn(0)!.firstWhere((s) => s.id == top.id);
    expect(recolored.stroke.color, isNotNull);
    expect(recolored.argb, isNot(top.argb));

    await pick(tester, 'pdf-delete');
    await tester.pumpAndSettle();
    expect(document.inkOn(0)!.map((s) => s.id), isNot(contains(top.id)));
    expect(document.inkOn(0), hasLength(1));
    expect(find.byKey(const Key('pdf-tool-pen')), findsOneWidget, reason: 'back to the tools');
    await closeApp(tester);
  });

  testWidgets('in dark mode the toolbar is dark; the ink on the white page stays dark', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final document = await openPdf(tester);
    await pick(tester, 'pdf-write');
    final bar = tester.element(find.byKey(const Key('pdf-tool-pen')));
    expect(bar.theme.colors.brightness, Brightness.dark, reason: 'the bar follows the appearance');
    await drag(tester, line(at(tester, 0.3, 0.3), at(tester, 0.7, 0.3)));
    expect(Color(document.inkOn(0)!.single.argb).computeLuminance(), lessThan(0.2), reason: 'dark ink');
    await pick(tester, 'pdf-tool-pen');
    await tester.pumpAndSettle();
    final panel = tester.element(find.byKey(const Key('canvas-ink-panel')));
    expect(panel.theme.colors.brightness, Brightness.dark);
    await closeApp(tester);
  });

  testWidgets('on a phone: ‹ title ⋯ floating, the bar at the bottom, the left edge writes (internal 1187)', (
    tester,
  ) async {
    await openPdf(tester);
    expect(find.byKey(const Key('phone-bar')), findsNothing);
    final top = find.byKey(const Key('phone-buttons'));
    for (final k in ['tab-back', 'phone-more']) {
      expect(
        find.descendant(of: top, matching: find.byKey(Key(k))),
        findsOneWidget,
        reason: k,
      );
    }
    expect(find.descendant(of: top, matching: find.textContaining('Paper')), findsOneWidget);
    expect(find.byKey(const Key('back-edge')), findsNothing, reason: 'the left edge writes');
    await pick(tester, 'pdf-write');
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('pdf-toolbar'));
    expectAtBottom(tester, bar);
    expectClear(tester, bar, top);
    expect(
      tester.getCenter(find.byKey(const Key('pdf-redo'))).dx,
      greaterThan(tester.getCenter(find.byKey(const Key('pdf-tool-eraser'))).dx),
      reason: 'undo and redo last',
    );
    await closeApp(tester);
  });

  testWidgets('on the folded Duo: the bar a rail up the column, at its foot (internal 1188)', (tester) async {
    const screen = Size(461, 1000);
    await openPdf(
      tester,
      size: screen,
      overrides: [verticalBarProvider.overrideWithValue(_TrailingCamera())],
    );
    await safeArea(tester, const EdgeInsets.only(right: 84, bottom: 34));
    await tester.pumpAndSettle();
    final pen = find.byKey(const Key('pdf-write'));
    expectOnScreen(tester, pen);
    expect(tester.getCenter(pen).dx, greaterThan(screen.width / 2), reason: 'by the thumb');
    await pick(tester, 'pdf-write');
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('pdf-toolbar')), rail = tester.getRect(bar);
    expect(rail.height, greaterThan(rail.width), reason: 'upright');
    expect(rail.center.dx, moreOrLessEquals(screen.width - 42), reason: 'in the column');
    expect(rail.bottom, greaterThan(screen.height / 2), reason: 'at its foot');
    expectOnScreen(tester, bar);
    expectClear(tester, bar, find.byKey(const Key('phone-buttons')));
    await pick(tester, 'pdf-tool-pen');
    await tester.pumpAndSettle();
    final panel = tester.getRect(find.byKey(const Key('canvas-ink-panel')));
    expect(panel.right, lessThanOrEqualTo(rail.left), reason: 'the pen’s panel beside the rail');
    expectOnScreen(tester, find.byKey(const Key('canvas-ink-panel')));
    await closeApp(tester);
  });

  testWidgets('a PDF that can’t be written on shows its pages without the toolbar', (tester) async {
    final document = await openPdf(tester, writable: false);
    expect(document.canEdit, isFalse);
    expect(find.byKey(const Key('pdf-toolbar')), findsNothing);
    expect(find.byKey(const Key('pdf-write')), findsNothing);
    expect(find.textContaining('Read Only'), findsOneWidget);
    await closeApp(tester);
  });

  for (final (name, size, key) in [
    ('phone', const Size(590, 1200), 'page-note'),
    ('computer', const Size(1100, 900), 'page-number'),
  ]) {
    testWidgets('the page in view is said all the time: by a phone’s name, in a wide page’s bar ($name)', (
      tester,
    ) async {
      await openPdf(tester, size: size);
      final note = find.byKey(Key(key));
      String said() {
        final text = tester.widget<Text>(
          find.descendant(of: note, matching: find.byType(Text), matchRoot: true),
        );
        return text.data ?? text.textSpan!.toPlainText();
      }

      expect(said(), '1 of 2');
      await tester.pump(const Duration(seconds: 5));
      expect(note, findsOneWidget);
      final wheel = tester.createGesture(kind: PointerDeviceKind.mouse);
      await (await wheel).addPointer(location: at(tester, 0.5, 0.5));
      tester.binding.handlePointerEvent(
        PointerScrollEvent(position: at(tester, 0.5, 0.5), scrollDelta: const Offset(0, 5000)),
      );
      await tester.pumpAndSettle();
      expect(said(), '2 of 2');
      tabsOf(tester).open(NoteDestination(VaultPath('Ideas.md')));
      await tester.pumpAndSettle();
      expect(note, findsNothing, reason: 'gone with the page');
      await closeApp(tester);
    });
  }

  testWidgets('a vault encrypting its PDFs asks once, at the first stroke: stop, or keep them', (
    tester,
  ) async {
    final sync = FakeSync(state(encrypted: true))..pdfsEncrypted = true;
    await openPdf(tester, sync: sync);
    await pick(tester, 'pdf-write');
    await drag(tester, line(at(tester, 0.3, 0.3), at(tester, 0.7, 0.3)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-encryption')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pdf-encryption-stop')));
    await tester.pumpAndSettle();
    expect(sync.calls, contains('pdfs plain'));
    await closeApp(tester);

    final keeping = FakeSync(state(encrypted: true))..pdfsEncrypted = true;
    await openPdf(tester, sync: keeping);
    await pick(tester, 'pdf-write');
    await drag(tester, line(at(tester, 0.3, 0.3), at(tester, 0.7, 0.3)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pdf-encryption-keep')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(PdfBoard)));
    expect(container.read(vaultConfigProvider)!.extra['pdfs'], 'encrypted');
    await drag(tester, line(at(tester, 0.3, 0.5), at(tester, 0.7, 0.5)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pdf-encryption')), findsNothing, reason: 'asked once');
    expect(keeping.calls, isNot(contains('pdfs plain')));
    await closeApp(tester);
  });
}
