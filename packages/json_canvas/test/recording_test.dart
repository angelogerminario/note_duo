// Recordings (CANVAS.md §4 "Recordings"): a stroke written while recording keeps its recording
// and time (`rec`, `at`) through the file, moves, colors, copies and merges; a text card keeps
// its own in `noteduo`, beside other apps' keys.
import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'merge_test.dart' show merged;
import 'support.dart';

const _rec = RecordedAt('r1', 1250);

InkStroke _heard(List<(double, double)> points, RecordedAt at) {
  final s = stroke(points);
  return InkStroke(tool: s.tool, color: s.color, width: s.width, points: s.points, recorded: at);
}

void main() {
  test('a stroke’s rec and at: read and written back between s and p', () {
    const file = '{"nodes":[{"id":"d","type":"group","x":0,"y":0,"width":50,"height":50,"label":"Drawing",'
        '"noteduo":{"ink":{"v":1,"x":0,"y":0,"w":50,"h":50,"strokes":['
        '{"t":"pen","s":3,"rec":"r1","at":1250,"p":"100 100 128 300 300 0"},'
        '{"t":"pen","s":3,"p":"100 200 128 300 300 0"}]}}}],"edges":[]}';
    final doc = CanvasDoc.decode(file);
    final strokes = doc.node('d')!.ink!.strokes;
    expect(strokes.map((s) => s.recorded), [_rec, null]);
    expect(doc.encode(), contains('{"t":"pen","s":3,"rec":"r1","at":1250,"p":"100 100 128 300 300 0"}'));
    expect(doc.encode(), contains('{"t":"pen","s":3,"p":"100 200 128 300 300 0"}'));
  });

  test('kept when strokes are drawn, joined, moved, recolored, copied', () {
    var (:doc, :id) = CanvasDoc().addStroke(_heard([(0, 0), (40, 0)], _rec))!;
    doc = doc.addStroke(_heard([(0, 8), (40, 8)], const RecordedAt('r1', 3000)))!.doc;
    expect(doc.node(id)!.ink!.strokes.map((s) => s.recorded?.ms), [1250, 3000], reason: 'joined');
    doc = doc.move({id}, 100, 50);
    doc = doc.setStrokeColor([(node: id, index: 1)], const CanvasColor('4'));
    final copy = doc.copyStrokes([(node: id, index: 1)], dx: 300)!;
    expect(copy.doc.node(copy.id)!.ink!.strokes.single.recorded, const RecordedAt('r1', 3000));
    final detached = doc.detachStrokes([(node: id, index: 0)])!;
    expect(detached.doc.node(detached.id)!.ink!.strokes.single.recorded, _rec);
    final back = CanvasDoc.decode(doc.encode());
    expect(back.node(id)!.ink!.strokes.map((s) => s.recorded), [_rec, const RecordedAt('r1', 3000)]);
  });

  test('a text card’s noteduo rec and at, beside other keys; gone when cleared', () {
    const file = '{"nodes":[{"id":"t","type":"text","text":"Hi","x":0,"y":0,"width":200,"height":60,'
        '"noteduo":{"rec":"r1","at":1250,"other":true}}],"edges":[]}';
    final doc = CanvasDoc.decode(file);
    expect(doc.node('t')!.recorded, _rec);
    expect(doc.encode(), contains('"noteduo":{"rec":"r1","at":1250,"other":true}'));
    final cleared = doc.update('t', (n) => n.withRecorded(null));
    expect(cleared.encode(), contains('"noteduo":{"other":true}'));
    final plain = CanvasDoc(nodes: [
      CanvasNode(id: 'n', content: const TextContent('x'), frame: const CanvasRect(0, 0, 10, 10)),
    ]);
    expect(plain.encode(), isNot(contains('noteduo')));
    final stamped = plain.update('n', (n) => n.withRecorded(_rec));
    expect(stamped.encode(), contains('"noteduo":{"rec":"r1","at":1250}'));
    expect(stamped.update('n', (n) => n.withRecorded(null)).encode(), isNot(contains('noteduo')));
    expect(stamped.node('n')!.copyWith(frame: const CanvasRect(5, 5, 10, 10)).recorded, _rec);
  });

  test('a merge keeps both sides’ timed strokes', () {
    final base = CanvasDoc().addStroke(stroke([(0, 0), (100, 0)], width: 2))!;
    final ours = base.doc.addStroke(_heard([(0, 10), (100, 10)], _rec))!.doc;
    final theirs = base.doc.addStroke(_heard([(0, 20), (100, 20)], const RecordedAt('r2', 40)))!.doc;
    final (:doc, :conflicts) = merged(base.doc, ours, theirs);
    expect(conflicts, isFalse);
    expect(
      doc.node(base.id)!.ink!.strokes.map((s) => s.recorded).toSet(),
      {null, _rec, const RecordedAt('r2', 40)},
    );
  });
}
