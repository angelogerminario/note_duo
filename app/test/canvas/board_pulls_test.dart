// Pulling arrows: where a pulled arrow lands, what letting go does.
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_pulls.dart';

CanvasNode card(String id, double x, double y, double w, double h) =>
    CanvasNode(id: id, content: TextContent(id), frame: CanvasRect(x, y, w, h));

final doc = CanvasDoc(
  nodes: [card('a', 0, 0, 240, 100), card('b', 300, 100, 200, 200), card('c', 0, 400, 200, 100)],
  edges: [
    CanvasEdge(id: 'e', fromNode: 'a', fromSide: CanvasSide.right, toNode: 'b', toSide: CanvasSide.left),
  ],
);

void main() {
  test('over a card the side near the pointer is targeted; in its middle, the shortest arrow', () {
    const out = Pull(NewArrow('a', CanvasSide.right), CanvasPoint(0, 0));
    expect(pullTo(doc, out, const CanvasPoint(495, 200)).target, (node: 'b', side: CanvasSide.right));
    expect(pullTo(doc, out, const CanvasPoint(440, 200)).target, (node: 'b', side: CanvasSide.left));
    expect(pullTo(doc, out, const CanvasPoint(100, 50)).target, isNull, reason: 'not onto itself');
    expect(pullTo(doc, out, const CanvasPoint(800, 800)).target, isNull);
  });

  test('let go over a card: an arrow from the dot’s side, selected', () {
    final pull = pullTo(
      doc,
      const Pull(NewArrow('a', CanvasSide.bottom), CanvasPoint(0, 0)),
      const CanvasPoint(100, 410),
    );
    final r = finishPull(doc, pull)!;
    final edge = r.doc.edge(r.select.edges.single)!;
    expect(
      (edge.fromNode, edge.fromSide, edge.toNode, edge.toSide),
      ('a', CanvasSide.bottom, 'c', CanvasSide.top),
    );
    expect(r.edit, isNull);
  });

  test('let go on the board: a connected text card there, entered from the facing side', () {
    final r = finishPull(doc, const Pull(NewArrow('a', CanvasSide.bottom), CanvasPoint(120, 300)))!;
    final id = r.edit!;
    expect(r.doc.node(id)!.frame, const CanvasRect(-10, 300, 260, 120));
    final edge = r.doc.edges.last;
    expect(
      (edge.fromNode, edge.fromSide, edge.toNode, edge.toSide),
      ('a', CanvasSide.bottom, id, CanvasSide.top),
    );
    expect(
      finishPull(doc, const Pull(NewArrow('a', CanvasSide.bottom), CanvasPoint(120, 130))),
      isNull,
      reason: 'let go near the dot: nothing',
    );
  });

  test('an arrow’s end or start moves to another card; let go elsewhere it stays', () {
    final end = pullTo(
      doc,
      const Pull(ArrowEnd('e', atStart: false), CanvasPoint(0, 0)),
      const CanvasPoint(10, 450),
    );
    expect(end.target?.node, 'c');
    final moved = finishPull(doc, end)!.doc.edge('e')!;
    expect((moved.fromNode, moved.toNode, moved.toSide), ('a', 'c', CanvasSide.left));
    final start = pullTo(
      doc,
      const Pull(ArrowEnd('e', atStart: true), CanvasPoint(0, 0)),
      const CanvasPoint(100, 405),
    );
    final restarted = finishPull(doc, start)!.doc.edge('e')!;
    expect((restarted.fromNode, restarted.fromSide, restarted.toNode), ('c', CanvasSide.top, 'b'));
    final overFixed = pullTo(
      doc,
      const Pull(ArrowEnd('e', atStart: false), CanvasPoint(0, 0)),
      const CanvasPoint(10, 10),
    );
    expect(overFixed.target, isNull, reason: 'its other end is on a');
    expect(finishPull(doc, overFixed), isNull);
  });

  test('a pull is drawn from the fixed end to the target, else to the pointer', () {
    final free = pullRoute(doc, const Pull(NewArrow('a', CanvasSide.right), CanvasPoint(270, 60)))!;
    expect((free.start, free.end), (const CanvasPoint(240, 50), const CanvasPoint(270, 60)));
    final over = pullRoute(
      doc,
      pullTo(
        doc,
        const Pull(NewArrow('a', CanvasSide.right), CanvasPoint(0, 0)),
        const CanvasPoint(310, 200),
      ),
    )!;
    expect(over.end, const CanvasPoint(300, 200));
  });
}
