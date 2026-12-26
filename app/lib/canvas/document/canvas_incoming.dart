import 'dart:isolate';

import 'package:json_canvas/json_canvas.dart';
import 'package:sync/sync.dart' show TextMerge;

/// What a canvas becomes when its file changed elsewhere while it had unsaved changes
/// (CANVAS.md §4 Sync): sync's merge by card and arrow id, key by key, ink stroke by stroke;
/// a text card changed on both sides merges word by word. Null when `theirs` isn't a canvas
/// (a file written halfway): the board keeps its own until the next change. No `base`: both
/// created the file (a sync).
typedef CanvasIncoming = ({CanvasDoc doc, bool conflict});

CanvasIncoming? canvasIncoming({required String? base, required String ours, required String theirs}) {
  final merged = CanvasMerge.merge(base: base, ours: ours, theirs: theirs, text: _mergeText);
  if (merged == null) return null;
  return (doc: CanvasDoc.decode(merged.text), conflict: merged.hasConflicts);
}

String? _mergeText(String base, String ours, String theirs) {
  final merged = TextMerge.merge(base: base, ours: ours, theirs: theirs);
  return merged.isClean ? merged.text : null;
}

/// Canvases with this many nodes and strokes are merged and written in a worker isolate.
const int canvasWorkInIsolateFrom = 1000;

bool _big(CanvasDoc doc) => doc.nodes.length + doc.strokeCount >= canvasWorkInIsolateFrom;

/// [canvasIncoming], off the UI isolate for a big canvas.
Future<CanvasIncoming?> canvasIncomingOf(
  CanvasDoc oursDoc, {
  required String? base,
  required String theirs,
}) async {
  if (!_big(oursDoc)) return canvasIncoming(base: base, ours: oursDoc.encode(), theirs: theirs);
  return _incomingInIsolate(oursDoc, base, theirs);
}

/// Top level: the closure takes only the documents and texts.
Future<CanvasIncoming?> _incomingInIsolate(CanvasDoc ours, String? base, String theirs) =>
    Isolate.run(() => canvasIncoming(base: base, ours: ours.encode(), theirs: theirs));

/// The file text of [doc], off the UI isolate for a big canvas.
Future<String> encodeCanvasOf(CanvasDoc doc) async => _big(doc) ? _encodeInIsolate(doc) : doc.encode();

Future<String> _encodeInIsolate(CanvasDoc doc) => Isolate.run(doc.encode);
