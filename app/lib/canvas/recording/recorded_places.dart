// A recording's file name, and where its writing is on the board (CanvasRecordings' helpers).
import 'dart:math' as math;

import 'package:json_canvas/json_canvas.dart';

/// A recording's file name (Obsidian's own recorder's): `Recording 20261126081500.m4a`.
String recordingName(DateTime started) {
  String two(int v) => v.toString().padLeft(2, '0');
  final d = started;
  return 'Recording ${d.year}${two(d.month)}${two(d.day)}${two(d.hour)}${two(d.minute)}${two(d.second)}.m4a';
}

/// When the recording named [name] started ([recordingName]); null for another file's name.
DateTime? recordingStart(String name) {
  final digits = RegExp(r'^Recording (\d{14})\.\w+$').firstMatch(name)?.group(1);
  if (digits == null) return null;
  int at(int from, int to) => int.parse(digits.substring(from, to));
  final d = DateTime(at(0, 4), at(4, 6), at(6, 8), at(8, 10), at(10, 12), at(12, 14));
  return recordingName(d).contains(digits) ? d : null; // not a 13th month
}

/// Where recording [id]'s strokes and text cards are; null when it wrote nothing.
CanvasRect? recordedBounds(CanvasDoc doc, String id) {
  CanvasRect? box;
  void add(CanvasRect? r) {
    if (r != null) box = box == null ? r : box!.union(r);
  }

  for (final n in doc.nodes) {
    if (n.ink case final ink?) {
      add(
        doc.strokeBoundsOf([
          for (final (i, s) in ink.strokes.indexed)
            if (s.recorded?.recording == id) (node: n.id, index: i),
        ]),
      );
    } else if (n.recorded?.recording == id) {
      add(n.frame);
    }
  }
  return box;
}

/// What a tap at [point] on recording [id]'s writing jumps to: the time of its stroke nearest
/// within [tolerance], else of its text card under the point; null for none.
int? recordedTimeAt(CanvasDoc doc, String id, CanvasPoint point, {required double tolerance}) {
  int? stroke, card;
  var nearest = tolerance;
  for (final n in doc.nodes) {
    if (n.ink case final ink?) {
      if (!n.frame.inset(-tolerance, -tolerance).contains(point)) continue;
      final placement = ink.placement(n.frame);
      for (final s in ink.strokes) {
        final at = s.recorded;
        if (at == null || at.recording != id) continue;
        final placed = placement.strokeToCanvas(s);
        final bounds = placed.bounds;
        if (bounds == null || !bounds.inset(-tolerance, -tolerance).contains(point)) continue;
        final d = math.max(0.0, InkGeometry.distanceToStroke(point, placed) - placed.width / 2);
        if (d <= nearest) (stroke, nearest) = (at.ms, d);
      }
    } else if (n.recorded case final at? when at.recording == id && n.frame.contains(point)) {
      card = at.ms;
    }
  }
  return stroke ?? card;
}
