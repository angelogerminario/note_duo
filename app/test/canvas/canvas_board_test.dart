// A canvas page on a fake vault: its cards, groups and a note card live from the note; pan,
// pinch and ⌘-scroll; cards far from the view aren't built; a change from elsewhere redraws
// the board; a file that isn't JSON Canvas says so.
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

String canvas(List<Map<String, Object?>> nodes, [List<Map<String, Object?>> edges = const []]) =>
    jsonEncode({'nodes': nodes, 'edges': edges});

Map<String, Object?> text(String id, String text, double x, double y) => {
  'id': id,
  'type': 'text',
  'text': text,
  'x': x,
  'y': y,
  'width': 240,
  'height': 100,
};

Finder rich(String text) => find.textContaining(text, findRichText: true);

void main() {
  final board = canvas(
    [
      {'id': 'g', 'type': 'group', 'label': 'Ideas', 'x': -20, 'y': -20, 'width': 600, 'height': 300},
      text('a', 'Hello **card**', 0, 0),
      {'id': 'n', 'type': 'file', 'file': 'Note.md', 'x': 300, 'y': 0, 'width': 260, 'height': 160},
      {
        'id': 'w',
        'type': 'link',
        'url': 'https://obsidian.md/canvas',
        'x': 0,
        'y': 140,
        'width': 240,
        'height': 80,
      },
    ],
    [
      {'id': 'e', 'fromNode': 'a', 'toNode': 'n', 'label': 'see'},
    ],
  );
  final files = {'Board.canvas': board, 'Note.md': '# Note\n\nBody line', 'Bad.canvas': 'not json'};
  CanvasDestination at(String path) => CanvasDestination(VaultPath(path));

  testWidgets('a canvas opens on its board: cards, a group, a live note card', (tester) async {
    await pumpNoteDuo(tester, await hostWith(files), alphaOpen());
    tabsOf(tester).open(at('Board.canvas'));
    await tester.pumpAndSettle();
    expect(find.byType(CanvasBoard), findsOneWidget);
    expect(find.text('Ideas'), findsOneWidget);
    expect(rich('Hello'), findsOneWidget);
    expect(rich('Body line'), findsOneWidget);
    expect(find.text('obsidian.md'), findsOneWidget, reason: 'its title strip');
    expect(find.text('https://obsidian.md/canvas'), findsOneWidget, reason: 'with no web views, the address');
    expect(find.byKey(const ValueKey('strip-n')), findsOneWidget);
    expect(find.byKey(const ValueKey('strip-a')), findsNothing, reason: 'text cards have no strip');

    await sessionOf(tester).vault.writeText(VaultPath('Note.md'), '# Note\n\nEdited elsewhere');
    await tester.pumpAndSettle();
    expect(rich('Edited elsewhere'), findsOneWidget, reason: 'a note card follows its note');
    await closeApp(tester);
  });

  testWidgets('drag pans, two fingers pinch, ⌘-scroll zooms around the pointer', (tester) async {
    await pumpNoteDuo(tester, await hostWith(files), alphaOpen());
    tabsOf(tester).open(at('Board.canvas'));
    await tester.pumpAndSettle();
    final v = tester.state<CanvasBoardState>(find.byType(CanvasBoard)).viewport;
    final center = tester.getCenter(find.byType(CanvasBoard));
    final local = tester.getSize(find.byType(CanvasBoard)).center(Offset.zero); // the viewport's
    v.set(1, Offset.zero);

    await tester.dragFrom(center, const Offset(100, 40));
    expect(v.offset, const Offset(100, 40));

    final a = await tester.startGesture(center - const Offset(50, 0));
    final b = await tester.startGesture(center + const Offset(50, 0));
    await a.moveBy(const Offset(-50, 0));
    await b.moveBy(const Offset(50, 0));
    await a.up();
    await b.up();
    expect(v.scale, closeTo(2, 1e-9));

    final world = v.toWorld(local);
    await simulateKeyDownEvent(LogicalKeyboardKey.metaLeft);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(center);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await simulateKeyUpEvent(LogicalKeyboardKey.metaLeft);
    expect(v.scale, closeTo(2 * 2.718281828, 1e-6));
    expect(v.toWorld(local).dx, closeTo(world.dx, 1e-6), reason: 'the point under the pointer stays');

    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 30)));
    expect(v.toWorld(local).dy, closeTo(world.dy + 30 / v.scale, 1e-6), reason: 'a plain scroll pans');
    await closeApp(tester);
  });

  testWidgets('cards far from the view aren’t built; a change from elsewhere redraws', (tester) async {
    final far = canvas([text('near', 'Near card', 0, 0), text('far', 'Far card', 100000, 0)]);
    await pumpNoteDuo(tester, await hostWith({'Far.canvas': far}), alphaOpen());
    tabsOf(tester).open(at('Far.canvas'));
    await tester.pumpAndSettle();
    tester.state<CanvasBoardState>(find.byType(CanvasBoard)).viewport.set(1, Offset.zero);
    await tester.pump();
    expect(rich('Near card'), findsOneWidget);
    expect(rich('Far card'), findsNothing);

    final next = canvas([text('near', 'Moved here from elsewhere', 0, 0)]);
    await sessionOf(tester).vault.writeText(VaultPath('Far.canvas'), next);
    await tester.pumpAndSettle();
    expect(rich('Moved here from elsewhere'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a file that isn’t JSON Canvas says so', (tester) async {
    await pumpNoteDuo(tester, await hostWith(files), alphaOpen());
    tabsOf(tester).open(at('Bad.canvas'));
    await tester.pumpAndSettle();
    expect(find.text('This file isn’t a valid canvas.'), findsOneWidget);
    await closeApp(tester);
  });
}
