import 'dart:async';

import 'package:json_canvas/json_canvas.dart';

import '../../platform/handwriting.dart';
import 'canvas_document.dart';

/// Reads the handwriting of an open canvas's drawings (CANVAS.md §4 "Drawings"): once the board has
/// been still for [delay], each drawing whose strokes weren't read as they are is read in turn (its
/// pen strokes; highlighter marks aren't writing) and the text kept in the drawing, not as an undo
/// step. Only on a device that reads handwriting and a canvas that can be changed; a drawing changed
/// while it is read is read again.
final class InkReading {
  InkReading(this.document, this.reader, {this.delay = const Duration(milliseconds: 1500)}) {
    document.addListener(_changed);
    _changed();
  }

  final CanvasDocument document;
  final HandwritingReader reader;
  final Duration delay;

  Timer? _timer;

  /// The board the wait is for: news that leaves it as it was (a save) doesn't start the wait again.
  CanvasDoc? _waitingOn;
  bool _reading = false;
  bool _disposed = false;

  void _changed() {
    if (_disposed || _reading || !reader.available || !document.canEdit) return;
    final doc = document.doc;
    if (!(doc?.nodes.any(_unread) ?? false)) return;
    if (identical(doc, _waitingOn) && (_timer?.isActive ?? false)) return;
    _waitingOn = doc;
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(_readAll()));
  }

  static bool _unread(CanvasNode node) => node.ink?.needsReading ?? false;

  Future<void> _readAll() async {
    _reading = true;
    try {
      final tried = <String>{};
      while (!_disposed && document.canEdit && !document.isInteracting) {
        final node = document.doc?.nodes.where(_unread).where((n) => !tried.contains(n.id)).firstOrNull;
        if (node == null) break;
        final ink = node.ink!, key = ink.strokesKey;
        final text = await reader.read([
          for (final s in ink.strokes)
            if (!s.tool.isHighlighter) (points: s.points, width: s.width),
        ]);
        if (text == null) break;
        if (_disposed) return;
        final kept = document.amend(
          (doc) => doc.update(node.id, (n) {
            final now = n.ink;
            return now == null || now.strokesKey != key
                ? n
                : n.copyWith(content: InkContent(now.withText(text)));
          }),
        );
        // Unchanged (the same text read) or changed meanwhile: not again in this pass.
        if (!kept) tried.add(node.id);
      }
    } finally {
      _reading = false;
    }
    // Strokes changed while reading: another pass once the board is still.
    _changed();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    document.removeListener(_changed);
  }
}
