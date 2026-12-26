import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_adds.dart';

void main() {
  test('a web address gets https:// when it has no scheme; text that isn’t one is refused', () {
    expect(normalizedUrl(' obsidian.md/canvas '), 'https://obsidian.md/canvas');
    expect(normalizedUrl('http://example.com'), 'http://example.com');
    for (final bad in ['', 'hello', 'two words.com', 'https://']) {
      expect(normalizedUrl(bad), isNull, reason: bad);
    }
  });

  test('new cards are centered where asked, their corner on the grid', () {
    final card = textCardAt(const CanvasPoint(400, 300));
    expect((card.frame.left, card.frame.top), (280.0, 240.0));
    expect(card.text, '');
  });

  test('a group goes around the selection with room, or is a blank one in the middle', () {
    final doc = CanvasDoc(
      nodes: [
        CanvasNode(id: 'a', content: const TextContent('A'), frame: const CanvasRect(0, 0, 100, 50)),
        CanvasNode(id: 'b', content: const TextContent('B'), frame: const CanvasRect(200, 100, 100, 50)),
      ],
    );
    final around = groupFor(doc, {'a', 'b'}, const CanvasPoint(0, 0)).frame;
    expect((around.left, around.top, around.right, around.bottom), (-20.0, -20.0, 320.0, 170.0));
    final blank = groupFor(doc, const {}, const CanvasPoint(1000, 1000)).frame;
    expect((blank.width, blank.height), (400.0, 300.0));
  });
}
