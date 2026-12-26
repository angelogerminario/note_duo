import 'dart:convert';
import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('ink storage', () {
    test('point text round trips', () {
      final s = InkStroke(points: Float64List.fromList([12.34, -5.67, 0.2, 13, -5, 1, 0, 0, 0]));
      expect(s.pointText, '123 -57 51 7 7 204 -130 50 -255');
      expect(InkStroke.parsePoints(s.pointText), s.quantized.points);
      expect(InkStroke.parsePoints('1 2'), isNull);
      expect(InkStroke.parsePoints('1 2 x'), isNull);
    });

    test('a drawing is a group node Obsidian can read', () {
      final added = CanvasDoc().addStroke(stroke([(100, 100), (150, 130)], color: CanvasColor.preset(1)))!;
      final text = added.doc.encode();
      // Standard JSON Canvas: a group node; the ink sits in one extra key.
      final object = jsonDecode(text) as Map<String, Object?>;
      final node = (object['nodes'] as List<Object?>).first as Map<String, Object?>;
      expect(node['type'], 'group');
      expect(node.keys.toSet(), {'id', 'type', 'x', 'y', 'width', 'height', 'label', 'noteduo'});
      // Obsidian shows the frame with a name that says what it is.
      expect(node['label'], 'Drawing');
      expect([node['x'], node['y'], node['width'], node['height']], [98, 98, 54, 34]);
      final back = CanvasDoc.decode(text);
      expect(back.node(added.id)!.ink!.strokes, hasLength(1));
      expect(back.node(added.id)!.ink!.strokes.first.color, CanvasColor.preset(1));
      expect(back.encode(), text);
    });

    test('a drawing keeps a name given in Obsidian; old ones get the label', () {
      const ink = '"noteduo":{"ink":{"v":1,"x":0,"y":0,"w":50,"h":50,"strokes":[{"t":"pen","s":3,"p":"100 100 128 300 300 0"}]}}';
      String file(String label) =>
          '{"nodes":[{"id":"d","type":"group","x":0,"y":0,"width":50,"height":50,$label$ink}],"edges":[]}';
      var named = CanvasDoc.decode(file('"label":"Sketch",'));
      expect(named.node('d')!.ink, isNotNull);
      named = named.update('d', (n) => n.copyWith(frame: n.frame.moveTo(20, 0)));
      expect(named.encode(), contains('"label":"Sketch"'));
      // A drawing saved before drawings had a label gets one the next time it is written.
      expect(CanvasDoc.decode(file('')).encode(), contains('"label":"Drawing"'));
    });

    test('nearby strokes join and far ones do not', () {
      var doc = CanvasDoc();
      final first = doc.addStroke(stroke([(0, 0), (50, 50)]))!;
      doc = first.doc;
      final near = doc.addStroke(stroke([(60, 60), (90, 20)]))!;
      doc = near.doc;
      final far = doc.addStroke(stroke([(500, 500), (520, 520)]))!;
      doc = far.doc;
      expect(near.id, first.id);
      expect(far.id, isNot(first.id));
      expect(doc.nodes, hasLength(2));
      expect(doc.strokeCount, 3);
      expect(doc.node(first.id)!.frame, const CanvasRect(-2, -2, 94, 64));
    });

    test('growing a drawing leaves old strokes untouched in the file', () {
      final added = CanvasDoc().addStroke(stroke([(100, 100), (150, 130)]))!;
      final before = added.doc.node(added.id)!.ink!.strokes.first.pointText;
      final doc = added.doc.addStroke(stroke([(60, 40), (110, 90)]))!.doc; // grows the box up and left
      expect(doc.node(added.id)!.ink!.strokes.first.pointText, before);
      // …and both still sit where they were drawn.
      final node = doc.node(added.id)!, ink = node.ink!;
      final placed = [for (final s in ink.strokes) ink.placement(node.frame).strokeToCanvas(s)];
      expect(placed[0].point(0), const CanvasPoint(100, 100));
      expect(placed[1].point(0), const CanvasPoint(60, 40));
    });

    test('moved and resized drawings carry their strokes', () {
      final added = CanvasDoc().addStroke(stroke([(0, 0), (100, 50)], width: 2))!;
      final id = added.id;
      // As if Obsidian moved and doubled the group.
      var doc = added.doc.update(id, (n) => n.copyWith(frame: const CanvasRect(199, 299, 204, 104)));
      doc = CanvasDoc.decode(doc.encode());
      final node = doc.node(id)!, ink = node.ink!;
      final placed = ink.placement(node.frame).strokeToCanvas(ink.strokes[0]);
      expect([placed.point(0), placed.point(1)], const [CanvasPoint(201, 301), CanvasPoint(401, 401)]);
      expect(placed.width, 4);
      // Drawing into a resized drawing settles it at the new size.
      doc = doc.addStroke(stroke([(300, 350), (310, 360)]))!.doc;
      final settled = doc.node(id)!, settledInk = settled.ink!;
      expect(settledInk.placement(settled.frame).isIdentityScale, isTrue);
      final first = settledInk.placement(settled.frame).strokeToCanvas(settledInk.strokes[0]);
      expect(first.point(first.length - 1), const CanvasPoint(401, 401));
    });

    test('the eraser removes strokes and empty drawings', () {
      final added = CanvasDoc().addStroke(stroke([(0, 0), (100, 0)]))!;
      final id = added.id;
      var doc = added.doc.addStroke(stroke([(0, 20), (100, 20)]))!.doc;
      doc = doc.copyWith(edges: [CanvasEdge(fromNode: id, toNode: id)]);
      expect(doc.eraseStrokes(const CanvasPoint(50, 60), 8), isNull);
      doc = doc.eraseStrokes(const CanvasPoint(50, 24), 8)!;
      expect(doc.strokeCount, 1);
      expect(doc.node(id)!.frame, const CanvasRect(-2, -2, 104, 4));
      doc = doc.eraseStrokes(const CanvasPoint(100, 3), 8)!;
      expect(doc.nodes, isEmpty);
      expect(doc.edges, isEmpty);
    });

    test('a newer ink format is left alone', () {
      final text = tabs('{¶»"nodes":[¶»»{"id":"i","type":"group","x":0,"y":0,"width":10,"height":10,'
          '"noteduo":{"ink":{"v":2,"strokes":[{"q":1}]}}}¶»],¶»"edges":[]¶}');
      final doc = CanvasDoc.decode(text);
      expect(doc.node('i')!.isInk, isFalse);
      expect(doc.encode(), text);
    });

    test('recoloring a drawing recolors its strokes', () {
      final added = CanvasDoc().addStroke(stroke([(0, 0), (10, 10)]))!;
      final doc = added.doc.setColor(CanvasColor.preset(5), nodes: {added.id});
      expect(doc.node(added.id)!.ink!.strokes.every((s) => s.color == CanvasColor.preset(5)), isTrue);
      expect(doc.node(added.id)!.color, isNull);
    });
  });

  group('ink storage', () {
    test('strokes read from a file are written back as they were', () {
      // Not how we write it (extra spaces, a plus sign), but valid: kept byte for byte.
      final text = tabs('{¶»"nodes":[¶»»{"id":"d","type":"group","x":0,"y":0,"width":50,"height":50,"label":"Drawing",'
          '"noteduo":{"ink":{"v":1,"x":0,"y":0,"w":50,"h":50,"strokes":[{"t":"marker","c":"#ff0000","s":2.5,'
          '"p":"100  100 +128 30 30 0"}]},"other":true}}¶»],¶»"edges":[]¶}');
      final doc = CanvasDoc.decode(text);
      final s = doc.node('d')!.ink!.strokes.single;
      expect(s.tool, InkTool.marker);
      expect(s.color, const CanvasColor('#ff0000'));
      expect(s.width, 2.5);
      expect([s.x(1), s.y(1), s.pressure(1)], [13, 13, 128 / 255]);
      expect(doc.encode(), text);
      // A new stroke joins; the old one stays as it was.
      final grown = doc.addStroke(stroke([(40, 40), (60, 60)]))!.doc.encode();
      expect(grown, contains('"p":"100  100 +128 30 30 0"'));
      expect(grown, contains('"other":true'));
    });

    test('damaged ink is shown as a group and kept', () {
      for (final strokes in ['[{"t":"pen"}]', '[{"p":"1 2"}]', '[7]', '"x"']) {
        final text = tabs('{¶»"nodes":[¶»»{"id":"d","type":"group","x":0,"y":0,"width":5,"height":5,'
            '"noteduo":{"ink":{"v":1,"strokes":$strokes}}}¶»],¶»"edges":[]¶}');
        final doc = CanvasDoc.decode(text);
        expect(doc.node('d')!.content, const GroupContent(), reason: strokes);
        expect(doc.encode(), text, reason: strokes);
      }
    });

    test('an empty stroke in a file is harmless', () {
      final doc = CanvasDoc.decode('{"nodes":[{"id":"d","type":"group","x":0,"y":0,"width":5,"height":5,'
          '"noteduo":{"ink":{"v":1,"x":0,"y":0,"w":5,"h":5,"strokes":[{"p":""},{"p":"20 20 128"}]}}}]}');
      expect(doc.node('d')!.ink!.strokes, hasLength(2));
      expect(doc.hit(const CanvasPoint(2, 2), tolerance: 4), const StrokeHit('d', 1));
      final erased = doc.eraseStrokes(const CanvasPoint(2, 2), 4)!;
      expect(erased.node('d')!.ink!.strokes, hasLength(1));
    });

    test('pressure is clamped and quantized to 0…255', () {
      final s = InkStroke(points: Float64List.fromList([0, 0, -1, 0.04, 0.05, 2]));
      expect(s.pointText, '0 0 0 0 1 255');
      expect(InkStroke.parsePoints('0 0 300 0 0 -400')!.toList(), [0, 0, 1, 0, 0, 0]);
    });
  });
}
