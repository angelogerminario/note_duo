// Files, photos and scans brought into the vault from the Files header's ＋ and a folder's menu, on
// a fake vault, pickers and scanner: where they land, what opens, what is said when it fails.
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/document_scanner.dart';
import 'package:note_duo/platform/files_picker.dart';
import 'package:note_duo/platform/pasteboard.dart';
import 'package:note_duo/platform/photo_picker.dart';

import '../../shell/support.dart';

PastedFile _file(String name) =>
    PastedFile(bytes: Uint8List.fromList([1, 2, 3]), name: name, extension: name.split('.').last);

final class _Files implements FilesPicker {
  List<PastedFile> files = const [];

  @override
  Future<List<PastedFile>> pick() async => files;
}

final class _Photos implements PhotoPicker {
  @override
  bool get hasCamera => false;

  @override
  Future<List<PastedFile>> pick() async => [_file('Beach.jpg'), _file('Boat.jpg')];

  @override
  Future<List<PastedFile>> takePhoto() async => const [];
}

final class _Scanner implements DocumentScanner {
  @override
  bool available = true;
  ScanFailed? fails;

  @override
  Future<Uint8List?> scan() async => fails == null ? Uint8List.fromList([37, 80, 68, 70]) : throw fails!;
}

void main() {
  late _Files files;
  late _Scanner scanner;
  setUp(() {
    files = _Files();
    scanner = _Scanner();
  });

  Future<void> open(WidgetTester tester, {Size size = const Size(1100, 900)}) async => pumpNoteDuo(
    tester,
    await hostWith({'Ideas.md': '# Ideas', 'Archive/Old.md': 'Old'}),
    alphaOpen(),
    sidebarFirst: true,
    size: size,
    overrides: [
      filesPickerProvider.overrideWithValue(files),
      photoPickerProvider.overrideWithValue(_Photos()),
      documentScannerProvider.overrideWithValue(scanner),
    ],
  );

  Future<void> pick(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1)); // the vault is listed again
    await tester.pumpAndSettle();
  }

  Future<List<String>> paths(WidgetTester tester) async => [
    for (final item in await sessionOf(tester).vault.allItems()) item.path.value,
  ];

  testWidgets('＋: files land at the root, the taken name kept apart; one alone opens', (tester) async {
    await open(tester);
    files.files = [_file('Data.zip'), _file('Ideas.md')];
    await pick(tester, 'files-menu');
    await pick(tester, 'menu-add-files');
    expect(await paths(tester), containsAll(['Data.zip', 'Ideas.md', 'Ideas 1.md']));
    expect(find.byKey(const Key('file-other')), findsNothing, reason: 'two came: neither opens');

    files.files = [_file('Table.zip')];
    await pick(tester, 'files-menu');
    await pick(tester, 'menu-add-files');
    expect(find.byKey(const Key('file-other')), findsOneWidget);

    files.files = const [];
    final before = await paths(tester);
    await pick(tester, 'files-menu');
    await pick(tester, 'menu-add-files');
    expect(await paths(tester), before, reason: 'cancelled');
    await closeApp(tester);
  });

  testWidgets('a phone: a folder’s menu brings photos and a scan into it', (tester) async {
    await open(tester, size: const Size(402, 874));
    await tester.longPress(sidebarRow('sidebar-file-Archive'));
    await tester.pumpAndSettle();
    await pick(tester, 'menu-add-photos');
    expect(await paths(tester), containsAll(['Archive/Beach.jpg', 'Archive/Boat.jpg']));

    await tester.longPress(sidebarRow('sidebar-file-Archive'));
    await tester.pumpAndSettle();
    await pick(tester, 'menu-scan');
    expect((await paths(tester)).where(RegExp(r'^Archive/Scan \d{14}\.pdf$').hasMatch), hasLength(1));
    expect(pageTitle(tester), startsWith('Scan '), reason: 'the scan opens');
    await closeApp(tester);
  });

  testWidgets('a scan that fails says why; no scanner, no row', (tester) async {
    await open(tester);
    scanner.fails = const ScanFailed('Note Duo can’t use the camera.');
    await pick(tester, 'files-menu');
    await pick(tester, 'menu-scan');
    expect(find.byKey(const Key('file-error')), findsOneWidget);
    expect(find.text('Note Duo can’t use the camera.'), findsOneWidget);
    await closeApp(tester);

    scanner.available = false;
    await open(tester);
    await pick(tester, 'files-menu');
    expect(find.byKey(const Key('menu-add-files')), findsOneWidget);
    expect(find.byKey(const Key('menu-scan')), findsNothing);
    await closeApp(tester);
  });
}
