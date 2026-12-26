// Canvases made to break the app: read without an error, and what can't be shown is kept as it was.
import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

CanvasNode _node(String fields) => CanvasDoc.decode('{"nodes":[{"id":"a",$fields}],"edges":[]}').nodes.single;

void main() {
  test('a file outside the vault is no file card, and is written back', () {
    for (final path in ['../secret.md', 'a/../../b.md', r'..\\b.md', r'a\u0000.md']) {
      final text =
          '{"nodes":[{"id":"a","type":"file","file":"$path","x":0,"y":0,"width":10,"height":10}],"edges":[]}';
      final doc = CanvasDoc.decode(text);
      expect(doc.nodes.single.content, const UnknownContent('file'), reason: path);
      expect(jsonEquals(parseJson(doc.encode()), parseJson(text)), isTrue, reason: path);
    }
    expect(_node('"type":"file","file":"a..b/c...md"').content, const FileContent('a..b/c...md'));
  });

  test('numbers past any canvas are finite', () {
    final node = _node('"type":"text","text":"","x":1e999,"y":-1e300,"width":1e308,"height":-1e999');
    expect(node.frame.left, 0);
    for (final v in [node.frame.top, node.frame.right, node.frame.bottom, node.frame.centerX]) {
      expect(v.isFinite, isTrue);
    }
    expect(_node('"type":"text","text":"","noteduo":{"rec":"r","at":1e999}').recorded, isNull);
  });

  test('ink out of bounds is no drawing', () {
    String ink(String p, [String s = '3']) =>
        '"type":"group","noteduo":{"ink":{"v":1,"x":0,"y":0,"w":1e999,"h":9,"strokes":[{"p":"$p","s":$s}]}}';
    expect(_node(ink('99999999999999999 0 0')).content, isA<GroupContent>());
    final drawing = (_node(ink('0 0 128 10 10 0', '1e999')).content as InkContent).drawing;
    expect(drawing.reference.width.isFinite, isTrue);
    expect(drawing.strokes.single.width, 3);
  });

  test('nesting without end is refused as text that is no canvas', () {
    for (final open in ['[', '{"a":']) {
      expect(() => CanvasDoc.decode('{"nodes":${open * 100000}'), throwsFormatException);
    }
    expect(parseJson('"${'[' * 1000}\\"${'{' * 1000}"'), isA<String>());
    expect(parseJson('[${'[],' * 1000}[]]'), hasLength(1001));
  });
}
