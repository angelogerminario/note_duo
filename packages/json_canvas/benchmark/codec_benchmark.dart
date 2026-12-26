// Timing of a heavy canvas: 200 cards, 150 arrows, 40 drawings × 50 strokes × 120 points
// (2,000 strokes, 240k points). Run AOT:
//   dart compile exe benchmark/codec_benchmark.dart -o build/bench && build/bench
// ignore_for_file: avoid_print
import 'dart:math';
import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';

void main() {
  final r = Random(1);
  var doc = CanvasDoc();
  for (var i = 0; i < 200; i++) {
    doc = doc.add(CanvasNode(
      id: 'c$i',
      content: TextContent('# Card $i\n${'Some text with **bold** and a [[link]]. ' * 4}'),
      frame: CanvasRect(r.nextInt(20000).toDouble(), r.nextInt(20000).toDouble(), 260, 120),
    ));
  }
  doc = doc.copyWith(edges: [
    for (var i = 0; i < 150; i++) CanvasEdge(id: 'e$i', fromNode: 'c${r.nextInt(200)}', toNode: 'c${r.nextInt(200)}'),
  ]);
  InkStroke scribble(double x0, double y0) {
    final p = Float64List(360);
    var x = x0, y = y0;
    for (var i = 0; i < 360; i += 3) {
      x += r.nextDouble() * 4 - 1;
      y += r.nextDouble() * 4 - 2;
      p[i] = x;
      p[i + 1] = y;
      p[i + 2] = r.nextDouble();
    }
    return InkStroke(width: 3, points: p);
  }

  for (var d = 0; d < 40; d++) {
    final x0 = 30000.0 + d * 1000, y0 = 0.0;
    for (var s = 0; s < 50; s++) {
      doc = doc.addStroke(scribble(x0 + r.nextDouble() * 100, y0 + s * 6))!.doc;
    }
  }
  final text = doc.encode();
  print('${doc.nodes.length} nodes, ${doc.edges.length} edges, ${doc.strokeCount} strokes, '
      '${(text.length / 1e6).toStringAsFixed(2)} MB');

  double ms(void Function() body, {int runs = 10}) {
    body();
    final watch = Stopwatch()..start();
    for (var i = 0; i < runs; i++) {
      body();
    }
    return watch.elapsedMicroseconds / runs / 1000;
  }

  late CanvasDoc decoded;
  print('decode: ${ms(() => decoded = CanvasDoc.decode(text)).toStringAsFixed(1)} ms');
  print('encode (strokes as read): ${ms(() => decoded.encode()).toStringAsFixed(1)} ms');
  print('encode (strokes built here): ${ms(() => CanvasDoc(nodes: doc.nodes, edges: doc.edges).encode()).toStringAsFixed(1)} ms');
  final last = decoded.nodes.last;
  final probe = scribble(last.frame.left + 10, last.frame.top + 10);
  print('add a stroke: ${ms(() => decoded.addStroke(probe), runs: 100).toStringAsFixed(3)} ms');
  final center = last.frame.center;
  print('hit test: ${ms(() => decoded.hit(center, tolerance: 6), runs: 100).toStringAsFixed(3)} ms');
  print('erase: ${ms(() => decoded.eraseStrokes(center, 8), runs: 100).toStringAsFixed(3)} ms');
  final ours = decoded.addStroke(probe)!.doc.encode();
  final theirs = decoded.addStroke(scribble(last.frame.left + 50, last.frame.top + 50))!.doc.encode();
  CanvasMergeResult? result;
  print('merge (both drew in the same drawing): '
      '${ms(() => result = CanvasMerge.merge(base: text, ours: ours, theirs: theirs)).toStringAsFixed(1)} ms '
      '(${result!.hasConflicts ? 'conflicts' : 'clean'})');
}
