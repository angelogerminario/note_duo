// Simulator only (scripts/test-ui.sh) — never run against a real vault. Writing on a
// PDF (docs/formats/PDF.md) on the test vault (mock files only;
// with `--dart-define=SHOTS=true`, a picture of each step): the test vault's Sample.pdf drawn
// by PDFium, a pen stroke on its first page saved into the file as an ink annotation (read
// back by PDFium from the file), a zoom in View, and undo taking the stroke out of the file.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/pdf/pdf_board.dart';
import 'package:note_duo/pdf/pdf_document.dart';
import 'package:note_duo/pdf/pdf_engine.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:pdf_ink/pdf_ink.dart' show PdfInk;
import 'package:vault/vault.dart';

import '../support.dart';

Future<void> _wait(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a PDF’s pages, a stroke saved into the file, read back; undo', (t) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    await t.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs), noNotifications],
        child: const NoteDuoApp(),
      ),
    );
    ProviderContainer container() => ProviderScope.containerOf(t.element(find.byType(NoteDuoApp)));
    Vault vault() => container().read(openVaultProvider).value!.vault;

    await pumpUntil(t, find.byKey(const Key('first-launch')));
    await createMockVault(t);
    await showPage(t);
    await pumpUntilIndexed(t, await mockFileCount());

    final pdf = VaultPath('Demo/Files/Sample.pdf');
    final before = (await vault().readBytes(pdf)).length;
    container().read(workspaceProvider.notifier).open(FileDestination(pdf));
    await pumpUntil(t, find.byKey(const Key('pdf-write')));
    await _wait(t, 1500);
    expect(find.byKey(const Key('file-write-on')), findsNothing, reason: 'Write on It is gone');
    await shot(t, 'pdf-file');
    final document = t.widget<PdfBoard>(find.byType(PdfBoard)).document;
    expect(document.canEdit, isTrue);
    final count = document.inkOn(0)?.length ?? 0;

    // A red pen stroke across the first page's top (the pen's panel: its types, colors, width).
    await t.tap(find.byKey(const Key('pdf-write')));
    await _wait(t, 600);
    await t.tap(find.byKey(const Key('pdf-tool-pen')));
    await _wait(t, 600);
    await shot(t, 'pdf-panel');
    await t.tap(find.byKey(const Key('ink-color-1')));
    await _wait(t, 300);
    await t.tap(find.byKey(const Key('pdf-tool-pen')));
    await _wait(t, 600);
    final view = t.getRect(find.byType(PdfBoard));
    final from = view.topLeft + Offset(view.width * 0.25, view.height * 0.25);
    final g = await t.startGesture(from);
    for (var i = 1; i <= 12; i++) {
      await g.moveTo(from + Offset(14.0 * i, 4.0 * (i % 3)));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    expect(document.inkOn(0), hasLength(count + 1));
    final id = document.inkOn(0)!.last.id;
    await _wait(t, PdfDocument.saveDelay.inMilliseconds + 1500);
    await shot(t, 'pdf-ink');
    expect(document.hasUnsavedChanges, isFalse);
    expect((await vault().readBytes(pdf)).length, greaterThan(before), reason: 'appended');

    // PDFium reads it back from the file.
    final engine = container().read(pdfEngineProvider)!;
    Future<List<PdfInk>> inkInFile() async {
      final source = await engine.open(pdf) as PdfSource;
      try {
        return (await source.pageInk(0))!.ink;
      } finally {
        await source.close();
      }
    }

    Future<List<String>> idsInFile() async => [for (final ink in (await inkInFile())) ink.id];

    // Its color comes back from the file as drawn: red, not black.
    final read = (await t.runAsync(inkInFile))!.firstWhere((ink) => ink.id == id);
    expect(read.argb, document.inkOn(0)!.last.argb);
    expect((read.argb >> 16) & 0xff, greaterThan(0xa0), reason: 'red');

    // View: a double tap zooms in, the tiles come sharp.
    await t.tap(find.byKey(const Key('pdf-tool-select')));
    await _wait(t, 300);
    final middle = view.center;
    await t.tapAt(middle);
    await t.pump(const Duration(milliseconds: 60));
    await t.tapAt(middle);
    await _wait(t, 1500);
    await shot(t, 'pdf-zoomed');

    await t.tap(find.byKey(const Key('pdf-undo')));
    await _wait(t, PdfDocument.saveDelay.inMilliseconds + 1500);
    expect(await t.runAsync(idsInFile), isNot(contains(id)));
  });
}
