// What the search finds in the files' text: a hit's line, and a canvas by its cards and handwriting.
// Mock files in memory.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/services/services.dart';
import 'package:obsidian_md/obsidian_md.dart' show SourceRange;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart' show SearchHit;

import '../../shell/support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('command-field')), text);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
}

void main() {
  final notes = {'Ideas.md': '# Ideas\n\nA zebra crossing near the garden.'};

  test('a hit’s line leaves out the title it starts with', () {
    SearchHit hit(String snippet, List<(int, int)> ranges) => SearchHit(
      path: VaultPath('Ideas.md'),
      title: 'Ideas',
      snippet: snippet,
      matchRanges: [for (final (a, b) in ranges) SourceRange(a, b)],
    );
    final (text, matches) = snippetOf(hit('Ideas A zebra here', [(0, 5), (8, 13)]));
    expect(text, 'A zebra here');
    expect(matches, [(2, 7)]);
    final (other, at) = snippetOf(hit('…a zebra', [(3, 8)]));
    expect(other, '…a zebra');
    expect(at, [(3, 8)]);
  });

  testWidgets('a canvas is found by its cards and its handwriting as read; a tap opens it', (tester) async {
    final canvas = CanvasDoc(
      nodes: [
        CanvasNode(id: 'c', content: const TextContent('Shopping'), frame: const CanvasRect(0, 0, 200, 80)),
        CanvasNode(
          id: 'd',
          content: InkContent(
            InkDrawing(
              reference: const CanvasRect(0, 100, 40, 40),
              strokes: [InkStroke(points: InkStroke.parsePoints('0 1000 128 400 0 0')!)],
            ).withText('giraffe food'),
          ),
          frame: const CanvasRect(0, 100, 40, 40),
        ),
      ],
    ).encode();
    await pumpNoteDuo(
      tester,
      await hostWith({...notes, 'Lists.canvas': canvas}),
      alphaOpen(),
      size: const Size(1100, 800),
    );
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    await _type(tester, 'giraffe');
    expect(_key('quick-switcher-hit:Lists.canvas'), findsOneWidget);
    expect(find.textContaining('giraffe food', findRichText: true), findsOneWidget);
    await tester.tap(
      find.descendant(of: _key('quick-switcher-hit:Lists.canvas'), matching: find.text('Lists')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CanvasBoard), findsOneWidget);
    await closeApp(tester);
  });
}
