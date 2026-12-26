// A vault file opened in a tab on a fake vault: an image to zoom, an SVG on a white sheet, a
// PDF in the app's view (PDFium faked here: `test/pdf`), other kinds with a card to open and
// share them, the errors in words, and the header's buttons.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/files/picture_info.dart';
import 'package:note_duo/features/files/picture_page.dart';
import 'package:note_duo/features/files/zoomable_image.dart';
import 'package:note_duo/pdf/pdf_board.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/surface/page_counter.dart';
import 'package:note_duo/surface/zoom_steps.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:pdf_ink/pdf_ink.dart' show PdfProblem;
import 'package:vault/vault.dart';

import '../../layout_rules.dart';
import '../../pdf/fake_pdf.dart';
import '../../shell/sidebar_corner_test.dart' show safeArea;
import '../../shell/support.dart';

/// A 1×1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// A 400×1600 PNG.
Future<Uint8List> _tall() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFF336699), BlendMode.src);
  final image = await recorder.endRecording().toImage(400, 1600);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

const _svg =
    '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="10"><rect width="20" height="10"/></svg>';

final class _FakeShareSheet implements ShareSheet {
  final shared = <(String, String, Rect)>[];

  @override
  Future<void> shareFile(String path, {required String name, required Rect origin}) async =>
      shared.add((path, name, origin));
}

/// The picture's place in its folder: by a phone's name, in a wide page's bar.
String _note(WidgetTester tester) {
  final number = find.byKey(const Key('page-number'));
  if (number.evaluate().isEmpty) return tester.widget<Text>(find.byKey(const Key('page-note'))).data!;
  final text = find.descendant(of: number, matching: find.byType(Text));
  return tester.widget<Text>(text).textSpan!.toPlainText();
}

void main() {
  late _FakeShareSheet share;
  late List<Uri> maps;

  setUp(() {
    share = _FakeShareSheet();
    maps = [];
  });

  Future<void> openFile(
    WidgetTester tester,
    String path, {
    PdfProblem? pdfProblem,
    Size size = const Size(590, 1200),
  }) async {
    final host = await hostWith({'Ideas.md': '# Ideas'});
    final fs = host.files['a']!;
    await fs.createFolder('Pictures');
    await fs.write('Pictures/Cat.png', _png);
    await fs.write('Pictures/Dog.png', _png);
    if (path == 'Pictures/Photo.jpg') {
      await fs.write(path, File('assets/test_vault/Demo/Files/Mountains.jpg').readAsBytesSync());
    }
    if (path == 'Pictures/Tall.png') await fs.write(path, (await tester.runAsync(_tall))!);
    await fs.write('Pets.md', utf8.encode('Our dog: ![[Dog.png]] and [[Data.zip]]'));
    await fs.write('Pictures/Broken.png', utf8.encode('not a picture'));
    await fs.write('Drawing.svg', utf8.encode(_svg));
    await fs.write('Broken.svg', utf8.encode('<svg'));
    await fs.write('Paper.pdf', utf8.encode('%PDF-1.7'));
    await fs.write('Data.zip', Uint8List(4));
    await pumpNoteDuo(
      tester,
      host,
      alphaOpen(),
      size: size,
      pdf: FakePdfEngine(FakePdfSource(), problem: pdfProblem),
      overrides: [
        fileViewsProvider.overrideWithValue(const FileViews(canOpen: false, canShare: true)),
        shareSheetProvider.overrideWithValue(share),
        mapOpenProvider.overrideWithValue((link) async {
          maps.add(link);
          return true;
        }),
        readableFilesProvider.overrideWithValue(
          ReadableFiles(
            root: '/vault',
            encrypted: () => false,
            read: (_) async => Uint8List(0),
            folder: '/nowhere',
            protection: FakeFileProtection(),
          ),
        ),
      ],
    );
    tabsOf(tester).open(FileDestination(VaultPath(path)));
    await tester.pumpAndSettle();
  }

  /// Lets the image or SVG decoder (real async work) finish, then the frames after it.
  Future<void> decode(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
  }

  testWidgets('an image opens to zoom, titled by its name', (tester) async {
    await openFile(tester, 'Pictures/Cat.png');
    expect(pageTitle(tester), 'Cat.png');
    expect(find.byType(ZoomableImage), findsOneWidget);
    expect(find.byKey(const Key('file-cant-show')), findsNothing);
    await closeApp(tester);
  });

  for (final size in [const Size(590, 1200), const Size(1100, 900)]) {
    testWidgets('the folder’s pictures: a tap in the strip, a key, a swipe, one page back (${size.width})', (
      tester,
    ) async {
      await openFile(tester, 'Ideas.md', size: size);
      tabsOf(
        tester,
      ).open(FileDestination(VaultPath('Pictures/Cat.png')), from: NoteDestination(VaultPath('Ideas.md')));
      await tester.pumpAndSettle();
      expect(_note(tester), '2 of 3');
      await tester.tap(find.byKey(const ValueKey('picture-Dog.png')));
      await tester.pumpAndSettle();
      expect(pageTitle(tester), startsWith('Dog'));
      expect(_note(tester), '3 of 3');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(pageTitle(tester), startsWith('Cat'));
      if (size.width < 700) {
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
        await tester.pumpAndSettle();
        expect(pageTitle(tester), startsWith('Dog'));
      }
      tabsOf(tester).goBack();
      await tester.pumpAndSettle();
      expect(pageTitle(tester), 'Ideas', reason: 'the pictures were one page of the history');
      await closeApp(tester);
    });
  }

  testWidgets('a phone’s picture: Info and the note that uses it, Share, Trash', (tester) async {
    await openFile(tester, 'Pictures/Dog.png');
    for (final k in ['picture-share', 'picture-info', 'picture-trash']) {
      expectOnScreen(tester, find.byKey(Key(k)));
    }
    await tester.tap(find.byKey(const Key('picture-share')));
    await tester.pumpAndSettle();
    expect(share.shared.single.$2, 'Dog.png');
    await tester.tap(find.byKey(const Key('picture-trash')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trash-notice')), findsOneWidget, reason: 'gone at once');
    await tester.tap(find.byKey(const Key('notice-undo')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Dog.png', reason: 'back, and shown');
    await tester.tap(find.byKey(const Key('picture-info')));
    await tester.pumpAndSettle();
    expect(find.text('PNG picture'), findsOneWidget);
    expect(find.byKey(const Key('picture-all-exif')), findsNothing, reason: 'the file has none');
    await tester.tap(find.byKey(const ValueKey('file-use-Pets.md')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Pets');
    expect(find.text('PNG picture'), findsNothing, reason: 'the sheet closed');
    await closeApp(tester);
  });

  for (final size in [const Size(393, 852), const Size(1300, 900)]) {
    testWidgets('a photo’s Info has its camera; All EXIF Data the rest, and back (${size.width})', (
      tester,
    ) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      await openFile(tester, 'Pictures/Photo.jpg', size: size);
      final phone = size.width < 700;
      await tester.tap(find.byKey(Key(phone ? 'picture-info' : 'toggle-inspector')));
      await tester.pumpAndSettle();
      await decode(tester);
      if (!phone) expect(find.byKey(const Key('inspector-tab-links')), findsNothing);
      expect(find.text('12 Jun 2026, 18:42'), findsOneWidget);
      expect(find.text('iPhone 17 Pro'), findsOneWidget);
      expect(find.text('Metering'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('picture-place')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picture-place')));
      expect(maps.single.toString(), contains('38.72'));
      await tester.ensureVisible(find.byKey(const Key('picture-all-exif')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picture-all-exif')));
      await tester.pumpAndSettle();
      expect(find.text('EXIF Data'), findsOneWidget);
      expect(find.text('Metering'), findsOneWidget);
      expect(find.text('Scene capture type'), findsOneWidget);
      await tester.tap(find.byKey(const Key('panel-back')));
      await tester.pumpAndSettle();
      expect(find.text('Metering'), findsNothing);
      expect(find.byKey(const Key('picture-all-exif')), findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('a window: the header’s Trash moves the picture to the trash', (tester) async {
    await openFile(tester, 'Pictures/Dog.png', size: const Size(1100, 900));
    await tester.tap(find.byKey(const Key('picture-trash')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trash-notice')), findsOneWidget);
    await closeApp(tester);
  });

  for (final (name, size) in [
    ('phone', const Size(393, 852)),
    ('folded Duo', const Size(461, 669)),
    ('window', const Size(1100, 900)),
    ('half a window', const Size(760, 700)),
  ]) {
    testWidgets('a picture is whole over the strip and what is at the bottom ($name)', (tester) async {
      await openFile(tester, 'Pictures/Tall.png', size: size);
      await decode(tester);
      final sheet = find.byKey(const Key('picture-sheet')), strip = find.byKey(const Key('picture-strip'));
      final bar = find.byKey(const Key('picture-bar')), phone = size.width < 700;
      expectOnScreen(tester, sheet);
      for (final f in [strip, bar]) {
        expectOnScreen(tester, f);
        expect(tester.getRect(sheet).bottom, lessThanOrEqualTo(tester.getRect(f).top));
      }
      expectAtBottom(tester, bar);
      if (!phone) {
        final zoom = find.byType(ZoomSteps);
        expectOnScreen(tester, zoom);
        expectClear(tester, strip, zoom);
      }
      for (final name in ['Cat.png', 'Dog.png', 'Tall.png']) {
        // A row wider than its room scrolls: the one shown is always in it.
        final small = find.byKey(ValueKey('picture-$name')).hitTestable();
        if (size.width != 760 || name == 'Tall.png') expect(small, findsOneWidget);
        if (phone && small.evaluate().isNotEmpty) expectClear(tester, small, bar);
      }
      await closeApp(tester);
    });
  }

  for (final size in [const Size(461, 669), const Size(1100, 900)]) {
    testWidgets(
      'the row scrolled shows the picture that comes to its middle, and stops on one (${size.width})',
      (tester) async {
        await openFile(tester, 'Pictures/Cat.png', size: size);
        final strip = find.byKey(const Key('picture-strip'));
        double middle(String name) => tester.getCenter(find.byKey(ValueKey('picture-$name'))).dx;
        final here = middle('Cat.png'), step = middle('Dog.png') - here;
        expect(here, closeTo(tester.getCenter(strip).dx, 1));
        final finger = await tester.startGesture(tester.getCenter(strip));
        await finger.moveBy(const Offset(-20, 0));
        await finger.moveBy(Offset(-step * 0.7, 0));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(pageTitle(tester), startsWith('Dog'), reason: 'while the finger is still on it');
        await finger.up();
        await tester.pumpAndSettle();
        expect(middle('Dog.png'), closeTo(here, 1), reason: 'it stops on it');
        expect(pageTitle(tester), startsWith('Dog'));
        // A tap still goes to one, after a scroll too.
        await tester.tap(find.byKey(const ValueKey('picture-Cat.png')));
        await tester.pumpAndSettle();
        expect(pageTitle(tester), startsWith('Cat'));
        expect(middle('Cat.png'), closeTo(here, 1));
        await closeApp(tester);
      },
    );
  }

  testWidgets('a window’s bar: as wide as the page, clear of the bar of screens, its steps show others', (
    tester,
  ) async {
    await openFile(tester, 'Pictures/Cat.png', size: const Size(1100, 900));
    await decode(tester);
    final bar = tester.getRect(find.byKey(const Key('picture-bar')));
    final page = tester.getRect(find.byType(PicturePage));
    expect((bar.left, bar.right, bar.bottom), (page.left, page.right, page.bottom));
    await tester.tap(find.byKey(const Key('page-next')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), startsWith('Dog'));
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    // At rest the bar of screens is a circle at the left of its place.
    final screens = tester.getRect(find.byKey(const Key('screen-bar')));
    final rest = screens.topLeft & Size.square(screens.height);
    for (final f in [find.byType(PageCounter), find.byKey(const Key('picture-strip'))]) {
      expect(tester.getRect(f).overlaps(rest), isFalse);
    }
    await closeApp(tester);
  });

  testWidgets('a phone’s bar is as wide as the screen, the Duo’s strip too', (tester) async {
    await openFile(tester, 'Pictures/Cat.png', size: const Size(461, 669));
    await safeArea(tester, const EdgeInsets.only(right: 84, bottom: 34));
    for (final k in ['picture-bar', 'picture-strip']) {
      final bar = tester.getRect(find.byKey(Key(k)));
      expect((bar.left, bar.right), (0, 461), reason: k);
    }
    expect(tester.getRect(find.byKey(const Key('picture-bar'))).bottom, 669);
    await closeApp(tester);
  });

  testWidgets('zoomed in, a swipe moves the picture, not to the next; the strip still goes there', (
    tester,
  ) async {
    await openFile(tester, 'Pictures/Tall.png');
    await decode(tester);
    final dog = find.byKey(const ValueKey('picture-Dog.png'));
    Future<void> doubleTap() async {
      final middle = tester.getCenter(find.byKey(const Key('picture-sheet')));
      await tester.tapAt(middle);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(middle);
      await tester.pumpAndSettle();
    }

    expect(dog.hitTestable(), findsOneWidget);
    await doubleTap();
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1200);
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Tall.png');
    await tester.tap(dog);
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Dog.png');
    await closeApp(tester);
  });

  testWidgets('a phone: a tap leaves the picture alone, another brings the bars back', (tester) async {
    await openFile(tester, 'Pictures/Tall.png', size: const Size(393, 852));
    await decode(tester);
    final more = find.byKey(const Key('phone-more')), info = find.byKey(const Key('picture-info'));
    for (final shown in [findsNothing, findsOneWidget]) {
      await tester.tapAt(tester.getCenter(find.byType(PageView)));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(more.hitTestable(), shown);
      expect(info.hitTestable(), shown);
    }
    await closeApp(tester);
  });

  testWidgets('a window: the corner’s zoom and arrows', (tester) async {
    await openFile(tester, 'Pictures/Tall.png', size: const Size(1100, 900));
    await decode(tester);
    String zoom() => tester.widget<Text>(find.byKey(const Key('zoom-value'))).data!;
    double height() => tester.getSize(find.byKey(const Key('picture-sheet'))).height;
    double shown() => tester.getRect(find.byKey(const Key('picture-sheet'))).height;
    expect(zoom(), 'Fit');
    final fitted = shown();
    await tester.tap(find.byKey(const Key('zoom-in')));
    await tester.pumpAndSettle();
    expect(zoom(), endsWith('%'));
    expect(shown(), greaterThan(fitted));
    expect(height(), fitted, reason: 'zoomed, not laid out again');
    await tester.tap(find.byKey(const Key('zoom-fit')));
    await tester.pumpAndSettle();
    expect((zoom(), shown()), ('Fit', fitted));
    await tester.tap(find.byKey(const Key('page-previous')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), startsWith('Dog'));
    await closeApp(tester);
  });

  testWidgets('an image that can’t be decoded says so', (tester) async {
    await openFile(tester, 'Pictures/Broken.png');
    await decode(tester);
    expect(find.byKey(const Key('file-cant-show')), findsOneWidget);
    expect(find.text('The image data couldn’t be read.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an SVG is drawn on a white sheet, grown to fit', (tester) async {
    await openFile(tester, 'Drawing.svg');
    await decode(tester);
    final drawing = find.descendant(of: find.byType(ZoomableImage), matching: find.byType(SvgPicture));
    expect(drawing, findsOneWidget);
    expect(tester.widget<ZoomableImage>(find.byType(ZoomableImage)).fill, isTrue);
    final sheet = tester.widget<DecoratedBox>(find.byKey(const Key('picture-sheet')));
    expect((sheet.decoration as BoxDecoration).color, const Color(0xFFFFFFFF));
    expect(find.byKey(const Key('file-cant-show')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('an SVG that can’t be drawn says so', (tester) async {
    await openFile(tester, 'Broken.svg');
    await decode(tester);
    expect(find.text('The SVG couldn’t be drawn.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a PDF shows in the app’s view, to write on; one PDFium can’t open says why', (tester) async {
    await openFile(tester, 'Paper.pdf');
    expect(find.byType(PdfBoard), findsOneWidget);
    expect(find.byKey(const Key('pdf-write')), findsOneWidget);
    expect(find.byKey(const Key('file-cant-show')), findsNothing);
    await closeApp(tester);

    await openFile(tester, 'Paper.pdf', pdfProblem: PdfProblem.password);
    expect(find.text('This PDF is locked with a password.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('another kind gets a card: its facts, Share and the note that uses it', (tester) async {
    await openFile(tester, 'Data.zip');
    expect(find.byKey(const Key('file-other')), findsOneWidget);
    final facts = tester.widget<Text>(find.byKey(const Key('file-card-facts'))).data!;
    expect(facts, startsWith('ZIP file · 4 bytes'));
    expectOnScreen(tester, find.byKey(const Key('file-other-share')));
    expect(find.byKey(const Key('file-other-open')), findsNothing, reason: 'Share is a phone’s way');
    await tester.tap(find.byKey(const Key('file-other-share')));
    await tester.pumpAndSettle();
    expect(share.shared.single.$1, '/vault/Data.zip');
    await tester.tap(find.byKey(const ValueKey('file-use-Pets.md')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Pets');
    await closeApp(tester);
  });

  testWidgets('a file gone from the vault can’t be shown', (tester) async {
    await openFile(tester, 'Pictures/Gone.png');
    expect(find.byKey(const Key('file-cant-show')), findsOneWidget);
    expect(find.text('“Gone.png” no longer exists.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the header’s Share shares the file', (tester) async {
    await openFile(tester, 'Pictures/Cat.png', size: const Size(1100, 800));
    await tester.tap(find.byKey(const Key('file-share')));
    await tester.pumpAndSettle();
    expect(share.shared, hasLength(1));
    final (path, name, origin) = share.shared.single;
    expect((path, name), ('/vault/Pictures/Cat.png', 'Cat.png'));
    expect(origin, tester.getRect(find.byKey(const Key('file-share'))), reason: 'the popover points at it');
    await closeApp(tester);
  });

  testWidgets('a phone’s ⋯: a file’s Share; a picture’s leaves out what its bar has', (tester) async {
    await openFile(tester, 'Data.zip');
    Future<void> menu() async {
      await tester.tap(find.byKey(const Key('phone-more')));
      await tester.pumpAndSettle();
    }

    await menu();
    await tester.tap(find.byKey(const Key('title-menu-share')));
    await tester.pumpAndSettle();
    final (path, _, origin) = share.shared.single;
    expect(path, '/vault/Data.zip');
    expect(
      origin.contains(tester.getCenter(find.byKey(const Key('phone-more')))),
      isTrue,
      reason: 'the popover points at ⋯',
    );

    tabsOf(tester).open(FileDestination(VaultPath('Pictures/Cat.png')));
    await tester.pumpAndSettle();
    await menu();
    expect(find.byKey(const Key('title-menu-share')), findsNothing);
    expect(find.byKey(const Key('title-menu-trash')), findsNothing);
    await tester.tapAt(const Offset(20, 600)); // closes the menu
    await tester.pumpAndSettle();

    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('phone-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('title-menu-share')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('notes and canvases have no file buttons', (tester) async {
    await openFile(tester, 'Pictures/Cat.png');
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('file-share')), findsNothing);
    await closeApp(tester);
  });
}
