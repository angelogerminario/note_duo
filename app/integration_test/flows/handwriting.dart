// Handwriting read on the simulator (with `--dart-define=SHOTS=true`, a picture of each step:
// `SHOT:<name>`): the test vault's mock handwriting (generated from a script font) read by Vision
// through the app's own bridge, its text kept in the drawing; find in page rings it. In the widget
// tests' harness, files in memory.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/services/test_vault.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../test/shell/support.dart' hide openFind;
import '../support.dart';

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the test vault’s handwriting is read, kept and found', (t) async {
    final demo = await loadTestVault();
    final canvas = utf8.decode(demo['Demo/Handwriting.canvas']!);
    await pumpNoteDuo(t, await hostWith({'Handwriting.canvas': canvas}), alphaOpen());
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    tabsOf(t).open(CanvasDestination(VaultPath('Handwriting.canvas')));
    await t.pumpAndSettle();
    final board = t.state<CanvasBoardState>(find.byType(CanvasBoard));
    InkDrawing drawing() => board.widget.document.doc!.nodes.map((n) => n.ink).nonNulls.single;
    expect(drawing().needsReading, isTrue);
    await shot(t, 'handwriting-unread');

    // Still for 1.5 s, then Vision.
    for (var i = 0; i < 200 && drawing().needsReading; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final text = drawing().text ?? '';
    // ignore: avoid_print
    print('READ: ${jsonEncode(text)}');
    expect(text.toLowerCase(), allOf(contains('groceries'), contains('milk'), contains('bread')));
    expect(text.split('\n'), hasLength(2), reason: 'two lines, top to bottom');
    expect(board.widget.document.canUndo, isFalse, reason: 'not an undo step');

    await openFind(t);
    await t.enterText(find.byKey(const Key('page-find-field')), 'milk');
    await t.pumpAndSettle();
    expect(board.found.value.matches, hasLength(1));
    await shot(t, 'handwriting-find');
    await _tap(t, 'page-find-done');

    await board.widget.document.flush();
    final saved = CanvasDoc.decode(await sessionOf(t).vault.readText(VaultPath('Handwriting.canvas')));
    expect(saved.nodes.map((n) => n.ink).nonNulls.single.text, text, reason: 'kept in the file');
  });
}
