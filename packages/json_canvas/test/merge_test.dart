import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

CanvasNode textCard(String id, String text, {double x = 0}) =>
    CanvasNode(id: id, content: TextContent(text), frame: CanvasRect(x, 0, 100, 60));

({CanvasDoc doc, bool conflicts}) merged(CanvasDoc? base, CanvasDoc ours, CanvasDoc theirs) {
  final result = CanvasMerge.merge(
    base: base?.encode(),
    ours: ours.encode(),
    theirs: theirs.encode(),
    text: (base, ours, theirs) => '$ours+$theirs',
  )!;
  return (doc: CanvasDoc.decode(result.text), conflicts: result.hasConflicts);
}

void main() {
  group('merge', () {
    test('both sides add, move and delete', () {
      var base = CanvasDoc(nodes: [textCard('a', 'A'), textCard('b', 'B', x: 200), textCard('c', 'C', x: 400)]);
      base = base.connect('a', null, 'c', null)!.doc;
      final ours = base.move({'a'}, 0, 50).add(textCard('o', 'ours', x: 600));
      final theirs = base
          .update('a', (n) => n.withColor(CanvasColor.preset(2)))
          .remove(nodes: {'c'})
          .add(textCard('t', 'theirs', x: 800));
      final (:doc, :conflicts) = merged(base, ours, theirs);
      expect(conflicts, isFalse);
      expect(doc.nodes.map((n) => n.id), ['a', 'b', 'o', 't']);
      expect(doc.node('a')!.frame.top, 50);
      expect(doc.node('a')!.color, CanvasColor.preset(2));
      expect(doc.edges, isEmpty); // its card was deleted
    });

    test('a changed card survives the other side\'s delete', () {
      final base = CanvasDoc(nodes: [textCard('a', 'A')]);
      final ours = base.remove(nodes: {'a'});
      final theirs = base.update('a', (n) => n.copyWith(content: const TextContent('edited')));
      expect(merged(base, ours, theirs).doc.node('a')!.text, 'edited');
    });

    test('text changed on both sides is merged as text', () {
      final base = CanvasDoc(nodes: [textCard('a', 'A')]);
      final ours = base.update('a', (n) => n.copyWith(content: const TextContent('O')));
      final theirs = base.update('a', (n) => n.copyWith(content: const TextContent('T')));
      final (:doc, :conflicts) = merged(base, ours, theirs);
      expect(doc.node('a')!.text, 'O+T');
      expect(conflicts, isFalse);
    });

    test('the same field changed both ways keeps ours and reports it', () {
      final base = CanvasDoc(nodes: [textCard('a', 'A')]);
      final ours = base.update('a', (n) => n.withColor(CanvasColor.preset(1)));
      final theirs = base.update('a', (n) => n.withColor(CanvasColor.preset(2)));
      final (:doc, :conflicts) = merged(base, ours, theirs);
      expect(doc.node('a')!.color, CanvasColor.preset(1));
      expect(conflicts, isTrue);
    });

    test('ink merges stroke by stroke', () {
      InkStroke line(double y) => stroke([(0, y), (100, y)], width: 2);
      final first = CanvasDoc().addStroke(line(0))!;
      final id = first.id;
      final base = first.doc.addStroke(line(10))!.doc;
      final ours = base.addStroke(line(-20))!.doc; // grows the box upwards
      final theirs = base.addStroke(line(30))!.doc.eraseStrokes(const CanvasPoint(50, 10), 3)!; // and downwards
      final (:doc, :conflicts) = merged(base, ours, theirs);
      expect(conflicts, isFalse);
      expect(doc.nodes, hasLength(1));
      final node = doc.node(id)!, ink = node.ink!;
      expect([for (final s in ink.strokes) ink.placement(node.frame).strokeToCanvas(s).y(0)], [0, -20, 30]);
      expect(node.frame, const CanvasRect(-1, -21, 102, 52));
    });

    test('unknown keys merge too', () {
      const base = '{"nodes":[{"id":"a","type":"text","text":"A","x":0,"y":0,"width":1,"height":1,"plugin":1}],'
          '"edges":[],"meta":{"a":1}}';
      const ours = '{"nodes":[{"id":"a","type":"text","text":"A","x":5,"y":0,"width":1,"height":1,"plugin":1}],'
          '"edges":[],"meta":{"a":1}}';
      const theirs = '{"nodes":[{"id":"a","type":"text","text":"A","x":0,"y":0,"width":1,"height":1,"plugin":2}],'
          '"edges":[],"meta":{"a":2}}';
      final text = CanvasMerge.merge(base: base, ours: ours, theirs: theirs)!.text;
      expect(text, allOf(contains('"x":5'), contains('"plugin":2'), contains('"meta":{"a":2}')));
      expect(CanvasMerge.merge(ours: 'nope', theirs: theirs), isNull);
    });
  });

  group('merge', () {
    test('top-level keys keep their order', () {
      const base = '{"nodes":[],"edges":[],"metadata":{"v":1}}';
      const ours = '{"nodes":[{"id":"a","type":"text","text":"A","x":0,"y":0,"width":1,"height":1}],"edges":[],"metadata":{"v":1}}';
      const theirs = '{"nodes":[],"edges":[],"metadata":{"v":2}}';
      final text = CanvasMerge.merge(base: base, ours: ours, theirs: theirs)!.text;
      expect(text, startsWith('{\n\t"nodes":[\n'));
      expect(text, endsWith('\t"metadata":{"v":2}\n}'));
    });

    test('text that cannot be merged keeps ours and reports it', () {
      final base = CanvasDoc(nodes: [textCard('a', 'A')]);
      final ours = base.update('a', (n) => n.copyWith(content: const TextContent('O')));
      final theirs = base.update('a', (n) => n.copyWith(content: const TextContent('T')));
      final result = CanvasMerge.merge(
        base: base.encode(),
        ours: ours.encode(),
        theirs: theirs.encode(),
        text: (_, _, _) => null,
      )!;
      expect(CanvasDoc.decode(result.text).node('a')!.text, 'O');
      expect(result.hasConflicts, isTrue);
    });

    test('a drawing moved on one side and drawn in on the other keeps ours', () {
      final base = CanvasDoc().addStroke(stroke([(0, 0), (50, 0)]))!;
      final ours = base.doc.addStroke(stroke([(0, 10), (50, 10)]))!.doc;
      final theirs = base.doc
          .update(base.id, (n) => n.copyWith(frame: n.frame.translate(100, 0)))
          .addStroke(stroke([(100, 20), (150, 20)]))!
          .doc;
      final result = CanvasMerge.merge(base: base.doc.encode(), ours: ours.encode(), theirs: theirs.encode())!;
      final doc = CanvasDoc.decode(result.text);
      expect(result.hasConflicts, isTrue);
      expect(doc.node(base.id)!.frame, ours.node(base.id)!.frame);
      expect(doc.node(base.id)!.ink!.strokes, hasLength(2));
    });

    test('the same stroke drawn on both sides of a moved drawing merges cleanly', () {
      final base = CanvasDoc().addStroke(stroke([(0, 0), (50, 0)]))!;
      final ours = base.doc.addStroke(stroke([(0, 10), (50, 10)]))!.doc;
      final theirs = base.doc
          .update(base.id, (n) => n.copyWith(frame: n.frame.translate(100, 0)))
          .addStroke(stroke([(100, 10), (150, 10)]))!
          .doc;
      final result = CanvasMerge.merge(base: base.doc.encode(), ours: ours.encode(), theirs: theirs.encode())!;
      expect(result.hasConflicts, isFalse);
      final node = CanvasDoc.decode(result.text).node(base.id)!;
      expect((node.frame, node.ink), (theirs.node(base.id)!.frame, theirs.node(base.id)!.ink));
    });

    test('no base, blank files and identical sides', () {
      final doc = CanvasDoc(nodes: [textCard('a', 'A')]);
      final same = CanvasMerge.merge(ours: doc.encode(), theirs: doc.encode())!;
      expect(same.text, doc.encode());
      expect(same.hasConflicts, isFalse);
      final added = CanvasMerge.merge(base: '', ours: '', theirs: doc.encode())!;
      expect(CanvasDoc.decode(added.text).nodes.map((n) => n.id), ['a']);
    });
  });
}
