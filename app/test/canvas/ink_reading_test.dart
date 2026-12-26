// Reading handwriting: an open canvas's drawings are read once the board is still, their text kept in
// the file but not as an undo step; a drawing changed while it is read is read again; nothing on a
// device without a reader or a canvas that can't change; highlighter marks aren't sent.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/document/canvas_document.dart';
import 'package:note_duo/canvas/document/ink_reading.dart';
import 'package:note_duo/platform/handwriting.dart';

import 'canvas_document_test.dart' show open, saved;

const _still = Duration(milliseconds: 30);

/// Reads every drawing as "writing N", N the number of pen strokes sent; [gate] holds a read.
final class _FakeReader implements HandwritingReader {
  _FakeReader({this.available = true});

  @override
  final bool available;
  final sent = <int>[];
  Completer<void>? gate;

  @override
  Future<String?> read(List<HandwritingStroke> strokes) async {
    sent.add(strokes.length);
    await gate?.future;
    return 'writing ${strokes.length}';
  }
}

InkStroke _stroke(double y, {InkTool tool = InkTool.pen}) =>
    InkStroke(tool: tool, points: InkStroke.parsePoints('${0} ${(y * 10).round()} 128 400 0 0')!);

Future<String> _draw(CanvasDocument document, double y, {InkTool tool = InkTool.pen}) async {
  late String id;
  document.apply((doc) {
    final added = doc.addStroke(_stroke(y, tool: tool))!;
    id = added.id;
    return added.doc;
  });
  return id;
}

/// Long enough for a read that must not come to have come.
Future<void> _wait() => Future<void>.delayed(_still * 4);

/// Waits for [done], however late a busy machine is (a fixed wait failed there).
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('read once still, kept in the file, not an undo step', () async {
    final document = await open();
    final reader = _FakeReader();
    final reading = InkReading(document, reader, delay: _still);
    final id = await _draw(document, 400);
    expect(document.canUndo, isTrue);
    await _until(() => document.doc!.node(id)!.ink!.text != null);
    final ink = document.doc!.node(id)!.ink!;
    expect((ink.text, ink.needsReading), ('writing 1', false));
    document.undo();
    expect(document.doc!.node(id), isNull, reason: 'the undo takes the stroke away, not the text');
    document.redo();
    await _wait();
    await document.flush();
    expect((await saved()).node(id)!.ink!.text, 'writing 1');
    expect(reader.sent, [1], reason: 'the redo brings the text back with the stroke');
    reading.dispose();
  });

  test('a drawing changed while read is read again; highlighter marks aren’t sent', () async {
    final document = await open();
    final reader = _FakeReader()..gate = Completer();
    final reading = InkReading(document, reader, delay: _still);
    final id = await _draw(document, 400);
    await _until(() => reader.sent.isNotEmpty);
    expect(reader.sent, [1]);
    document.apply((doc) => doc.addStroke(_stroke(402))!.doc); // joins it while it is read
    document.apply((doc) => doc.addStroke(_stroke(404, tool: InkTool.marker))!.doc);
    reader.gate!.complete();
    reader.gate = null;
    await _until(() => document.doc!.node(id)!.ink!.text == 'writing 2');
    final ink = document.doc!.node(id)!.ink!;
    expect(ink.strokes, hasLength(3));
    expect((ink.text, ink.needsReading), ('writing 2', false));
    expect(reader.sent, [1, 2]);
    reading.dispose();
  });

  test('nothing without a reader, or on a canvas that can’t change', () async {
    final document = await open();
    final none = _FakeReader(available: false);
    final reading = InkReading(document, none, delay: _still);
    final id = await _draw(document, 400);
    await _wait();
    expect(none.sent, isEmpty);
    expect(document.doc!.node(id)!.ink!.text, isNull);
    reading.dispose();

    final text = document.doc!.encode();
    final readOnly = await open(text: text, readOnly: true);
    final reader = _FakeReader();
    final readingRo = InkReading(readOnly, reader, delay: _still);
    await _wait();
    expect(reader.sent, isEmpty);
    readingRo.dispose();
  });
}
