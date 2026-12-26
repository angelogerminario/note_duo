import 'dart:convert';

import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('codec', () {
    test('reads every node kind', () {
      final doc = CanvasDoc.decode(obsidianSample);
      expect(doc.nodes.map((n) => n.id), ['g1', 'a', 'b', 'c', 'z']);
      expect(doc.node('g1')!.content, const GroupContent(label: 'Plan'));
      expect(doc.node('a')!.content, const TextContent('# Hello\n"quoted" \\ ünïcode 🎉'));
      expect(doc.node('a')!.color, CanvasColor.preset(1));
      expect(doc.node('b')!.content, const FileContent('Projects/Duo.md', subpath: '#Goals'));
      expect(doc.node('c')!.content, const LinkContent('https://example.com'));
      expect(doc.node('c')!.color!.rgb, 0xFF8800);
      expect(doc.node('z')!.content, const UnknownContent('hologram'));
      expect(doc.node('b')!.frame, const CanvasRect(320, 0, 300, 300));
      final e1 = doc.edge('e1')!, e2 = doc.edge('e2')!;
      expect(e1.fromSide, CanvasSide.right);
      expect(e1.toSide, CanvasSide.left);
      expect(e1.label, 'leads to');
      expect(e1.direction, CanvasEdgeDirection.forward);
      expect(e2.fromSide, isNull);
      expect(e2.direction, CanvasEdgeDirection.backward);
    });

    test('writes back exactly what Obsidian wrote', () {
      expect(CanvasDoc.decode(obsidianSample).encode(), obsidianSample);
    });

    // Found by the mock canvases (mock_canvas_test.dart): untouched arrows and groups lost keys
    // that spell out a default.
    test('explicit defaults and empty values are written back as read', () {
      final text = tabs('{¶»"nodes":[¶'
          '»»{"id":"g","type":"group","x":0,"y":0,"width":10,"height":10,"label":"","color":""},¶'
          '»»{"id":"a","type":"text","text":"","x":0,"y":0,"width":10,"height":10}¶'
          '»],¶»"edges":[¶'
          '»»{"id":"e","fromNode":"a","fromEnd":"none","toNode":"g","toEnd":"arrow","color":"","label":""}¶'
          '»]¶}');
      final doc = CanvasDoc.decode(text);
      expect(doc.encode(), text);
      expect(doc.node('g')!.color, isNull);
      expect(doc.edge('e')!.label, isNull);
      // Changing them writes Obsidian's way.
      final changed = doc
          .updateEdge('e', (e) => e.withDirection(CanvasEdgeDirection.both).withLabel('x'))
          .update('g', (n) => n.withColor(CanvasColor.preset(2)))
          .encode();
      expect(changed, contains('{"id":"e","fromNode":"a","fromEnd":"arrow","toNode":"g","toEnd":"arrow","color":"","label":"x"}'));
      expect(changed, contains('"label":"","color":"2"}'));
    });

    test('keeps unknown keys through edits', () {
      var doc = CanvasDoc.decode(obsidianSample);
      doc = doc
          .update('a', (n) => n.copyWith(content: const TextContent('changed')).withColor(null))
          .move({'z'}, 10, 0)
          .updateEdge('e2', (e) => e.withDirection(CanvasEdgeDirection.both).withLabel('x'));
      final text = doc.encode();
      expect(
        text,
        contains('{"id":"a","type":"text","text":"changed","x":0,"y":0,"width":250,"height":120,'
            '"styleAttributes":{"shape":"pill"}}'),
      );
      expect(text, contains('{"id":"z","type":"hologram","x":11,"y":2,"width":3,"height":4,"depth":9}'));
      expect(text, contains('"background":"bg.png","backgroundStyle":"cover"'));
      expect(
        text,
        contains('{"id":"e2","fromNode":"b","fromEnd":"arrow","toNode":"c","pathfindingMethod":"square","label":"x"}'),
      );
      expect(text, contains('"metadata":{"version":"1.0-1.0","frontmatter":{}}'));
      expect(CanvasDoc.decode(text), CanvasDoc.decode(doc.encode()));
    });

    test('a new canvas is standard JSON Canvas', () {
      var doc = CanvasDoc();
      expect(doc.encode(), '{\n\t"nodes":[],\n\t"edges":[]\n}');
      doc = doc
          .add(CanvasNode(id: 'a', content: const TextContent('A'), frame: const CanvasRect(0.4, 0.6, 100, 50)))
          .add(CanvasNode(id: 'b', content: const LinkContent('https://a.b'), frame: const CanvasRect(200, 0, 100, 50)));
      doc = doc.copyWith(edges: [
        CanvasEdge(id: 'e', fromNode: 'a', fromSide: CanvasSide.right, toNode: 'b', toSide: CanvasSide.left),
      ]);
      expect(
        doc.encode(),
        tabs('{¶'
            '»"nodes":[¶'
            '»»{"id":"a","type":"text","text":"A","x":0,"y":1,"width":100,"height":50},¶'
            '»»{"id":"b","type":"link","url":"https://a.b","x":200,"y":0,"width":100,"height":50}¶'
            '»],¶'
            '»"edges":[¶'
            '»»{"id":"e","fromNode":"a","fromSide":"right","toNode":"b","toSide":"left"}¶'
            '»]¶'
            '}'),
      );
      // Any standard JSON reader agrees.
      final object = jsonDecode(doc.encode()) as Map<String, Object?>;
      expect(object['nodes'], hasLength(2));
    });

    test('empty and broken files', () {
      expect(CanvasDoc.decode('').isEmpty, isTrue);
      expect(CanvasDoc.decode(' \n\t').isEmpty, isTrue);
      expect(CanvasDoc.decode('{}').isEmpty, isTrue);
      expect(() => CanvasDoc.decode('[1,2]'), throwsFormatException);
      expect(() => CanvasDoc.decode('{"nodes":['), throwsFormatException);
    });

    test('JSON escapes and numbers', () {
      final value = parseJson(r'{"a":"é🎉\n","b":-1.5e2,"c":[true,false,null],"d":0.25}') as Map<String, Object?>;
      expect(value['a'], 'é🎉\n');
      expect(value['b'], -150);
      expect(compactJson(value), r'{"a":"é🎉\n","b":-150,"c":[true,false,null],"d":0.25}');
    });
  });

  group('codec', () {
    test('strings are written as JSON.stringify writes them', () {
      expect(compactJson('a"b\\c/d'), r'"a\"b\\c/d"');
      expect(compactJson('\b\f\n\r\t\u0000\u001f\u007f'), r'"\b\f\n\r\t\u0000\u001f' '\u007f"');
      expect(compactJson('é🎉 '), '"é🎉 "');
      // Lone surrogates (JavaScript strings can hold them) are escaped; pairs are not.
      expect(compactJson('x\uD83Dy\uDE00z'), r'"x\ud83dy\ude00z"');
      expect(compactJson(parseJson(r'"\ud83d"')), r'"\ud83d"');
      expect(compactJson(parseJson(r'"😀"')), '"😀"');
    });

    test('numbers are written as JavaScript prints them', () {
      String n(num v) => compactJson(v);
      expect(n(1.0), '1');
      expect(n(-0.0), '0');
      expect(n(1.5), '1.5');
      expect(n(0.1 + 0.2), '0.30000000000000004');
      expect(n(1e-7), '1e-7');
      expect(n(0.000001), '0.000001');
      expect(n(9007199254740992.0), '9007199254740992');
      expect(n(1e20), '100000000000000000000');
      expect(n(1e21), '1e+21');
      expect(n(double.infinity), '0');
      expect(n(12345678901234567), '12345678901234567');
    });

    test('a byte order mark at the start is skipped', () {
      expect(CanvasDoc.decode('﻿$obsidianSample').nodes, hasLength(5));
    });

    test('duplicate node ids get a new id; broken items are dropped', () {
      final doc = CanvasDoc.decode('{"nodes":[{"id":"a","x":0},{"id":"a","x":1},7],'
          '"edges":[{"id":"e","fromNode":"a"},{"id":"f","fromNode":"a","toNode":"a"}]}');
      expect(doc.nodes, hasLength(2));
      expect(doc.nodes[0].id, 'a');
      expect(doc.nodes[1].id, isNot('a'));
      expect(doc.nodes[1].id, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(doc.edges.map((e) => e.id), ['f']);
    });

    test('keys keep their place and top-level keys before the nodes stay there', () {
      final text = tabs('{¶»"metadata":{"b":1,"a":[1,2.5,"x"]},¶»"edges":[],¶»"nodes":[¶'
          '»»{"x":1,"id":"n","y":2,"type":"text","text":"t","width":3,"height":4,"z":null}¶»]¶}');
      expect(CanvasDoc.decode(text).encode(), text);
    });

    test('decode ∘ encode keeps every model value (fuzz)', () {
      for (var seed = 0; seed < 300; seed++) {
        final doc = randomDoc(seed);
        final back = CanvasDoc.decode(doc.encode());
        expect(back.encode(), doc.encode(), reason: 'seed $seed');
        expect(back.nodes.map((n) => n.content), doc.nodes.map((n) => n.content), reason: 'seed $seed');
        expect(back.edges.map((e) => (e.fromSide, e.toSide, e.direction, e.color, e.label)),
            doc.edges.map((e) => (e.fromSide, e.toSide, e.direction, e.color, e.label)),
            reason: 'seed $seed');
      }
    });
  });
}
