// A canvas embedded in a note (CANVAS.md §3 "Embedded in a note"), on a fake vault: the board
// shows in the note's card, live on the canvas's document; one finger scrolls the note, two
// pan the board, a double tap fits it; `|500` sets its height; the arrow opens the canvas.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FCard;
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/canvas.dart';
import 'package:note_duo/design/design.dart' show ChromeButton;
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_bar_test.dart' show map;

final embed = find.byKey(const ValueKey('canvas-embed-Map.canvas'), skipOffstage: false);

String doc(String link) =>
    '# Doc\n\nIntro text\n\n$link\n\n${[for (var i = 0; i < 60; i++) 'Line $i'].join('\n\n')}\n';

Future<void> openDoc(WidgetTester tester, String link, {String canvas = ''}) async {
  await pumpNoteDuo(
    tester,
    await hostWith({'Doc.md': doc(link), 'Map.canvas': canvas.isEmpty ? map : canvas}),
    alphaOpen(),
  );
  tabsOf(tester).open(note('Doc.md'));
  await tester.pumpAndSettle();
}

Finder cardText(String text) => find.descendant(of: embed, matching: find.text(text, findRichText: true));

void main() {
  test('an embed body’s height: |H or |WxH, 160…1200, 360 without', () {
    expect(embedBodyHeight(null), 360);
    expect(embedBodyHeight('500'), 500);
    expect(embedBodyHeight('100'), 160);
    expect(embedBodyHeight('300x700'), 700);
    expect(embedBodyHeight('5000'), 1200);
    expect(embedBodyHeight('wide'), 360);
  });

  testWidgets('the board shows in the note, live on the canvas’s document', (tester) async {
    await openDoc(tester, '![[Map.canvas|500]]');
    expect(embed, findsOneWidget);
    expect(tester.getSize(embed).height, 500);
    expect(cardText('a'), findsOneWidget);
    expect(cardText('b'), findsOneWidget);

    final container = ProviderScope.containerOf(tester.element(embed));
    final document = container.read(canvasDocumentProvider(VaultPath('Map.canvas'))).requireValue!;
    document.apply((d) => d.remove(nodes: {'b'}));
    await tester.pump();
    expect(cardText('b'), findsNothing);
  });

  testWidgets('one finger scrolls the note; two pan the board; a double tap fits it', (tester) async {
    await openDoc(tester, '![[Map.canvas]]');
    final a = tester.getTopLeft(cardText('a'));
    final intro = tester.getTopLeft(find.text('Intro text', findRichText: true));

    // Two fingers: the board pans, the note stays.
    final middle = tester.getCenter(embed);
    final f1 = await tester.createGesture(kind: PointerDeviceKind.touch, pointer: 1);
    final f2 = await tester.createGesture(kind: PointerDeviceKind.touch, pointer: 2);
    await f1.down(middle - const Offset(40, 0));
    await f2.down(middle + const Offset(40, 0));
    for (var i = 1; i <= 5; i++) {
      await f1.moveTo(middle - const Offset(40, 0) + Offset(0, 10.0 * i));
      await f2.moveTo(middle + const Offset(40, 0) + Offset(0, 10.0 * i));
    }
    await f1.up();
    await f2.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Intro text', findRichText: true)), intro);
    expect(tester.getTopLeft(cardText('a')).dy, greaterThan(a.dy + 30));

    // A double tap fits it again.
    await tester.tapAt(middle);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(middle);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(cardText('a')), a);
    expect(embed, findsOneWidget, reason: 'a double tap doesn’t put the caret there');

    // One finger: the note scrolls, the board with it.
    final top = tester.getTopLeft(embed).dy;
    await tester.dragFrom(middle, const Offset(0, -200));
    await tester.pumpAndSettle();
    final moved = tester.getTopLeft(embed).dy - top;
    expect(moved, lessThan(-100));
    expect(tester.getTopLeft(cardText('a')).dy - a.dy, closeTo(moved, 0.5));
  });

  testWidgets('the card’s arrow opens the canvas; an empty canvas says so', (tester) async {
    await openDoc(tester, '![[Map.canvas]]', canvas: '{"nodes":[],"edges":[]}');
    expect(find.descendant(of: embed, matching: find.textContaining('Empty canvas')), findsOneWidget);
    final card = find.ancestor(of: embed, matching: find.byType(FCard));
    await tester.tap(find.descendant(of: card, matching: find.byType(ChromeButton)).first);
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.current.destination, CanvasDestination(VaultPath('Map.canvas')));
    expect(find.byKey(const Key('canvas-toolbar')), findsOneWidget);
  });
}
