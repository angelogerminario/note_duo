import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

CanvasDoc sample() {
  var doc = CanvasDoc().add(card('a', 0, 0)).add(card('b', 300, 0)).add(card('c', 0, 300));
  doc = doc.connect('a', CanvasSide.right, 'b', CanvasSide.left)!.doc;
  return doc.connect('a', null, 'c', null)!.doc;
}

void main() {
  group('editing', () {
    test('removing a card removes its arrows', () {
      var doc = sample().remove(nodes: {'b'});
      expect(doc.nodes.map((n) => n.id), ['a', 'c']);
      expect(doc.edges, hasLength(1));
      expect(doc.edges[0].toNode, 'c');
      doc = doc.remove(edges: {doc.edges[0].id});
      expect(doc.edges, isEmpty);
    });

    test('connect rejects self and duplicates', () {
      final doc = sample();
      expect(doc.connect('a', null, 'a', null), isNull);
      expect(doc.connect('a', null, 'nope', null), isNull);
      final again = doc.connect('a', CanvasSide.right, 'b', CanvasSide.left)!;
      expect(again.id, doc.edges[0].id);
      expect(again.doc.edges, hasLength(2));
    });

    test('groups go under cards and carry their contents', () {
      final grouped = sample().group({'a', 'b'}, label: 'G')!;
      var doc = grouped.doc;
      expect(doc.nodes.first.id, grouped.id);
      expect(doc.node(grouped.id)!.frame, const CanvasRect(-20, -20, 440, 100));
      expect(doc.contentsOfGroup(grouped.id).toSet(), {'a', 'b'});
      doc = doc.move(doc.movingSet({grouped.id}), 10, 5);
      expect(doc.node('a')!.frame.origin, const CanvasPoint(10, 5));
      expect(doc.node('b')!.frame.origin, const CanvasPoint(310, 5));
      expect(doc.node('c')!.frame.origin, const CanvasPoint(0, 300));
    });

    test('duplicate copies arrows between the copies', () {
      final copies = sample().duplicate({'a', 'b'});
      final doc = copies.doc;
      expect(copies.ids, hasLength(2));
      expect(doc.nodes, hasLength(5));
      expect(doc.edges, hasLength(3));
      final added = doc.edges[2];
      expect({added.fromNode, added.toNode}, copies.ids.toSet());
      expect(doc.node(copies.ids[0])!.frame.origin, const CanvasPoint(20, 20));
    });

    test('a pasteboard fragment round trips through text', () {
      final text = sample().fragment({'a', 'b'}).encode();
      final inserted = CanvasDoc().insert(CanvasDoc.decode(text), dx: 5, dy: 5);
      expect(inserted.ids, hasLength(2));
      expect(inserted.doc.edges, hasLength(1));
      expect(inserted.ids, isNot(contains('a')));
    });

    test('stacking and alignment', () {
      var doc = sample().bringToFront({'a'});
      expect(doc.nodes.map((n) => n.id), ['b', 'c', 'a']);
      doc = doc.sendToBack({'c'});
      expect(doc.nodes.map((n) => n.id), ['c', 'b', 'a']);
      doc = doc.align({'a', 'b', 'c'}, CanvasAlignment.right);
      expect(doc.nodes.every((n) => n.frame.right == 400), isTrue);
      doc = doc.align({'a', 'c'}, CanvasAlignment.top);
      expect(doc.node('c')!.frame.top, 0);
    });

    test('resize keeps a minimum size', () {
      final doc = sample().resize('a', const CanvasRect(5, 5, 1, 1));
      expect(doc.node('a')!.frame, const CanvasRect(5, 5, 60, 40));
    });

    test('history undoes and redoes', () {
      final history = CanvasHistory();
      var doc = sample();
      final original = doc;
      history.record(doc);
      doc = doc.remove(nodes: {'a'});
      final changed = doc;
      doc = history.undo(doc)!;
      expect(doc, original);
      expect(history.canRedo, isTrue);
      doc = history.redo(doc)!;
      expect(doc, changed);
      expect(history.canRedo, isFalse);
      expect(history.canUndo, isTrue);
      history.record(doc);
      expect(history.undoStack, hasLength(2));
    });
  });

  group('editing', () {
    test('edits leave the original document as it was', () {
      final doc = sample();
      final text = doc.encode();
      doc
        ..remove(nodes: {'a'})
        ..move({'b'}, 5, 5)
        ..setColor(CanvasColor.preset(3), nodes: {'c'}, edges: {doc.edges[0].id})
        ..bringToFront({'a'})
        ..addStroke(stroke([(0, 0), (5, 5)]));
      expect(doc.encode(), text);
    });

    test('an edge can be re-attached, recolored and relabeled', () {
      final doc = sample();
      final id = doc.edges[0].id;
      final edited = doc.updateEdge(
        id,
        (e) => e.withTo('c', CanvasSide.top).withColor(CanvasColor.preset(2)).withLabel('to c'),
      );
      final e = edited.edge(id)!;
      expect((e.toNode, e.toSide, e.color, e.label), ('c', CanvasSide.top, CanvasColor.preset(2), 'to c'));
      expect(e.withFrom('b', null).fromSide, isNull);
      expect(e.withLabel(null).label, isNull);
    });

    test('history keeps at most its limit', () {
      final history = CanvasHistory(limit: 3);
      for (var i = 0; i < 5; i++) {
        history.record(CanvasDoc().add(card('$i', 0, 0)));
      }
      expect(history.undoStack.map((d) => d.nodes.single.id), ['2', '3', '4']);
    });

    test('the nearest side of a card', () {
      const rect = CanvasRect(0, 0, 100, 60);
      expect(CanvasSide.nearest(rect, const CanvasPoint(50, -10)), CanvasSide.top);
      expect(CanvasSide.nearest(rect, const CanvasPoint(130, 30)), CanvasSide.right);
      expect(CanvasSide.nearest(rect, const CanvasPoint(40, 70)), CanvasSide.bottom);
      expect(CanvasSide.nearest(rect, const CanvasPoint(-5, 20)), CanvasSide.left);
    });
  });
}
