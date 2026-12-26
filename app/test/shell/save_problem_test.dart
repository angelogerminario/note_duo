// A note or a canvas that can't be saved, the disk refusing it for real: said on its page with Try
// Again until a save works, its edits kept, also when its tab closes; nothing said for a note
// deleted elsewhere.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/surface/toolbar_edge.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import 'support.dart';

Finder key(String key) => find.byKey(Key(key));

final banner = key('save-problem-banner');
final tryAgain = key('save-try-again');
final toast = key('save-problem');
final plans = VaultPath('Plans.md');

late FakeVaultHost host;

Future<void> openNote(WidgetTester tester, {Size size = const Size(590, 1200)}) async {
  host = await hostWith({'Plans.md': 'A list.\n', 'Other.md': '# Other\n'});
  await pumpNoteDuo(tester, host, alphaOpen(), size: size);
  tabsOf(tester).open(note('Plans.md'));
  await tester.pumpAndSettle();
}

NoteDocument documentOf(WidgetTester tester) =>
    containerOf(tester).read(noteDocumentProvider(plans)).requireValue!;

/// Types [text] at the start of the note.
void type(WidgetTester tester, String text) =>
    documentOf(tester).apply(DocEdit(0, 0, text, TextSel.collapsed(text.length)));

/// The save's delay, and what follows it.
Future<void> saved(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<String> file(String path) async => utf8.decode(await host.files['a']!.read(path));

void main() {
  for (final size in const [Size(390, 844), Size(1100, 800)]) {
    testWidgets('a note says it on its page; Try Again saves it ($size)', (tester) async {
      await openNote(tester, size: size);
      host.refuses = (path) => path.endsWith('.md');
      type(tester, 'New. ');
      await saved(tester);
      expect(find.text('Couldn’t save this note: the disk is full'), findsOneWidget);
      expectOnScreen(tester, banner);
      expectHittable(tester, tryAgain);
      expect(toast, findsNothing, reason: 'the page tells it');

      await tester.tap(tryAgain);
      await tester.pumpAndSettle();
      expect(banner, findsOneWidget, reason: 'still refused');
      host.refuses = (_) => false;
      await tester.tap(tryAgain);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
      expect(await file('Plans.md'), 'New. A list.\n');
      await closeApp(tester);
    });
  }

  testWidgets('the next edit saves it too; the editor keeps its state as the banner comes', (tester) async {
    await openNote(tester);
    final editor = tester.state(find.byType(NoteEditor));
    host.refuses = (path) => path.endsWith('.md');
    type(tester, 'One. ');
    await saved(tester);
    expect(banner, findsOneWidget);
    expect(tester.state(find.byType(NoteEditor)), same(editor));
    host.refuses = (_) => false;
    type(tester, 'Two. ');
    await saved(tester);
    expect(banner, findsNothing);
    expect(await file('Plans.md'), 'Two. One. A list.\n');
    await closeApp(tester);
  });

  testWidgets('its tab closed: said in a toast, kept, and there when the note is opened again', (
    tester,
  ) async {
    await openNote(tester);
    host.refuses = (path) => path.endsWith('.md');
    final said = <String>[];
    containerOf(tester).listen(saveProblemsProvider, (_, next) => said.add(next!.words));
    type(tester, 'New. ');
    tabsOf(tester).open(note('Other.md'));
    await tester.pump();
    for (var i = 0; i < 4 && said.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.descendant(of: toast, matching: find.textContaining('Couldn’t save “Plans”')),
      findsOneWidget,
    );
    await saved(tester);
    expect(said, hasLength(1));

    tabsOf(tester).open(note('Plans.md'));
    await tester.pumpAndSettle();
    expect(documentOf(tester).doc.text, 'New. A list.\n');
    expect(banner, findsOneWidget);
    host.refuses = (_) => false;
    // Leaving the app saves everything still waiting.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await saved(tester);
    expect(await file('Plans.md'), 'New. A list.\n');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await closeApp(tester);
  });

  testWidgets('a note deleted elsewhere is no failed save', (tester) async {
    await openNote(tester);
    type(tester, 'New. ');
    host.refuses = (path) => path.endsWith('.md');
    await host.files['a']!.delete('Plans.md');
    documentOf(tester).deletedRemotely('iPad');
    await saved(tester);
    expect(banner, findsNothing);
    expect(toast, findsNothing);
    await closeApp(tester);
  });

  for (final edge in [ToolbarEdge.top, ToolbarEdge.bottom]) {
    testWidgets('a canvas says it too, clear of its toolbar at the ${edge.name}', (tester) async {
      final board = jsonEncode({
        'nodes': [
          {'id': 'a', 'type': 'text', 'text': 'Hi', 'x': 0, 'y': 0, 'width': 200, 'height': 100},
        ],
        'edges': <Object>[],
      });
      host = await hostWith({'Board.canvas': board});
      await pumpNoteDuo(
        tester,
        host,
        alphaOpen(),
        size: const Size(1100, 800),
        preferences: MemoryPreferencesStore({'canvas.toolbarEdge': edge.name}),
      );
      tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
      await tester.pumpAndSettle();
      host.refuses = (path) => path.endsWith('.canvas');
      tester.widget<CanvasBoard>(find.byType(CanvasBoard)).document.apply((d) => d.move({'a'}, 40, 0));
      await saved(tester);
      expect(find.text('Couldn’t save this canvas: the disk is full'), findsOneWidget);
      expectOnScreen(tester, banner);
      expectClear(tester, banner, key('canvas-toolbar'));
      host.refuses = (_) => false;
      await tester.tap(tryAgain);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
      expect(await file('Board.canvas'), contains('"x":40'));
      await closeApp(tester);
    });
  }
}
