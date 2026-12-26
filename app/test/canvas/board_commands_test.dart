// The selection buttons' rules: the selection's shared color and direction, where pasted
// cards go, what copied cards read as elsewhere.
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_commands.dart';
import 'package:note_duo/canvas/board/board_selection.dart';

CanvasNode card(String id, CanvasContent content, {CanvasColor? color, double x = 0}) =>
    CanvasNode(id: id, content: content, frame: CanvasRect(x, 0, 100, 50), color: color);

void main() {
  final red = CanvasColor.preset(1);
  final doc = CanvasDoc(
    nodes: [
      card('a', const TextContent('Alpha'), color: red),
      card('b', const LinkContent('https://obsidian.md'), color: red, x: 200),
      card('c', const FileContent('Notes/Plan.md'), x: 400),
    ],
    edges: [
      CanvasEdge(id: 'e', fromNode: 'a', toNode: 'b', color: red),
      CanvasEdge(id: 'f', fromNode: 'b', toNode: 'c').withDirection(CanvasEdgeDirection.both),
    ],
  );

  test('the color the whole selection shares, else none', () {
    expect(selectionColorOf(doc, CanvasSelection(nodes: {'a', 'b'}, edges: {'e'})), red);
    expect(selectionColorOf(doc, CanvasSelection(nodes: {'a', 'c'})), isNull);
    expect(selectionColorOf(doc, CanvasSelection(nodes: {'c'})), isNull);
  });

  test('arrows share a direction or none; a direction is set on all of them', () {
    expect(directionOf(doc, {'e'}), CanvasEdgeDirection.forward);
    expect(directionOf(doc, {'e', 'f'}), isNull);
    final both = withDirection(doc, {'e', 'f'}, CanvasEdgeDirection.none);
    expect(directionOf(both, {'e', 'f'}), CanvasEdgeDirection.none);
  });

  test('pasted cards: centered where asked, a grid step off originals in view, else in the middle', () {
    final fragment = doc.fragment({'a'});
    const view = CanvasRect(-100, -100, 600, 400);
    CanvasRect pasted(({CanvasDoc doc, List<String> ids})? r) => r!.doc.node(r.ids.single)!.frame;
    expect(pasted(pasteFragment(doc, fragment, at: const CanvasPoint(500, 500), visible: view)).left, 450);
    expect(pasted(pasteFragment(doc, fragment, visible: view)), const CanvasRect(20, 20, 100, 50));
    const away = CanvasRect(1000, 1000, 600, 400);
    expect(pasted(pasteFragment(doc, fragment, visible: away)), const CanvasRect(1250, 1175, 100, 50));
    expect(pasteFragment(doc, CanvasDoc(), visible: view), isNull);
  });

  test('copied cards read as their texts, addresses and links elsewhere', () {
    expect(
      clipboardTextOf(doc.fragment({'a', 'b', 'c'})),
      'Alpha\n\nhttps://obsidian.md\n\n[[Notes/Plan.md]]',
    );
  });

  test('pasted text: a web address makes a web card, other text a text card', () {
    expect(
      pastedTextCard('obsidian.md', const CanvasPoint(0, 0)).content,
      const LinkContent('https://obsidian.md'),
    );
    expect(pastedTextCard('Two words', const CanvasPoint(0, 0)).text, 'Two words');
  });
}
