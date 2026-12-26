// Handwriting's text (CANVAS.md §4 "Drawings"): a drawing keeps the text read from its strokes
// and the key of the strokes it was read from; it is written between `h` and `strokes`, kept
// while the strokes change (then stale), and through merges.
import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

import 'merge_test.dart' show merged;
import 'support.dart';

const _file = '{"nodes":[{"id":"d","type":"group","x":0,"y":0,"width":50,"height":50,"label":"Drawing",'
    '"noteduo":{"ink":{"v":1,"x":0,"y":0,"w":50,"h":50,"text":"buy milk","textOf":"22a1ad54",'
    '"strokes":[{"t":"pen","s":3,"p":"100 100 128 300 300 0"}]}}}],"edges":[]}';

InkDrawing _ink(CanvasDoc doc, String id) => doc.node(id)!.ink!;

void main() {
  test('read and written back as read; the key is FNV-1a of the point texts', () {
    final doc = CanvasDoc.decode(_file);
    final ink = _ink(doc, 'd');
    expect((ink.text, ink.textOf, ink.strokesKey, ink.needsReading), ('buy milk', '22a1ad54', '22a1ad54', false));
    expect(
      doc.encode(),
      contains('"h":50,"text":"buy milk","textOf":"22a1ad54","strokes":[{"t":"pen","s":3,"p":"100 100 128 300 300 0"}]'),
    );
  });

  test('never read: no fields; read: the text and its key; changed strokes: stale, the text kept', () {
    final added = CanvasDoc().addStroke(stroke([(0, 0), (40, 10)]))!;
    var ink = _ink(added.doc, added.id);
    expect((ink.text, ink.textOf, ink.needsReading), (null, null, true));
    expect(added.doc.encode(), isNot(contains('"text"')));

    final read = added.doc.update(added.id, (n) => n.copyWith(content: InkContent(ink.withText('  hello \n'))));
    ink = _ink(read, added.id);
    expect((ink.text, ink.textOf == ink.strokesKey, ink.needsReading), ('hello', true, false));
    expect(CanvasDoc.decode(read.encode()).encode(), read.encode());
    expect(_ink(CanvasDoc.decode(read.encode()), added.id), ink);

    final more = read.addStroke(stroke([(0, 12), (40, 14)]))!;
    expect(more.id, added.id, reason: 'joins the drawing');
    final grown = _ink(more.doc, added.id);
    expect((grown.text, grown.needsReading), ('hello', true));
    expect(grown.strokesKey, isNot(ink.strokesKey));

    final erased = read.eraseStrokes(const CanvasPoint(20, 5), 3);
    expect(erased?.node(added.id), isNull, reason: 'its only stroke erased: the drawing goes');
    expect(InkDrawing().needsReading, isFalse, reason: 'nothing to read');
  });

  test('a merge keeps the text, stale when the strokes changed', () {
    final first = CanvasDoc().addStroke(stroke([(0, 0), (100, 0)], width: 2))!;
    final id = first.id;
    final base = first.doc;
    final ours = base.update(id, (n) => n.copyWith(content: InkContent(n.ink!.withText('line'))));
    final theirs = base.addStroke(stroke([(0, 10), (100, 10)], width: 2))!.doc;
    final (:doc, :conflicts) = merged(base, ours, theirs);
    final ink = _ink(doc, id);
    expect((conflicts, ink.strokes.length, ink.text, ink.needsReading), (false, 2, 'line', true));
  });
}
