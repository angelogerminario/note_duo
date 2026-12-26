import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../ink/canvas_palette.dart';
import '../../ink/ink_environment.dart';
import '../../ink/ink_input.dart';
import '../../ink/ink_tool.dart';
import '../../ink/live_ink.dart';
import '../../surface/board_viewport.dart';
import '../document/canvas_document.dart';
import 'board_lasso.dart';
import 'board_selection.dart';

/// Ink on the board (CANVAS.md §3–4): while a drawing tool is picked, [inkInput] takes the
/// pointers; a stroke joins the drawing it touches (or is near), else starts one; the eraser
/// takes the ink it touches or whole strokes ([EraserKind]); the lasso selects ([BoardLasso]).
/// One undo step per stroke or per touch of the eraser.
mixin BoardInk<T extends StatefulWidget> on State<T> {
  CanvasDocument get document;
  BoardState get board;
  BoardViewport get viewport;
  InkEnvironment get inkEnvironment;
  void endEditing();

  /// A pointer went down on the board.
  void pressed();

  /// The parts of a stroke to keep (on a paper canvas, those on the pages: `BoardPaper`).
  List<Float64List> onPaper(Float64List points);

  /// Where the stroke being drawn shows, in canvas points (a paper canvas's pages); null: anywhere.
  Path? pagesInView();

  /// The board's size on the screen (what the lasso's move sees).
  Size get boardSize;

  /// The stroke being drawn (dispose it with the board).
  final liveInk = LiveInk();
  late final _eraser = BoardEraser(() => document, () => board.eraser);
  late final _lasso = BoardLasso(() => document, () => board, () {
    final r = viewport.visibleWorld(boardSize);
    return CanvasRect(r.left, r.top, r.width, r.height);
  });

  /// When in the recording going on the last pointer went down: the stroke's time.
  RecordedAt? _downAt;

  /// [child] (the board's own input), with its pointers drawing, erasing, panning and pinching
  /// while a drawing tool is picked.
  Widget inkInput(CanvasPalette palette, Widget child) {
    final tool = board.tool, style = board.styleOf(tool);
    return InkInput(
      enabled: tool.isDrawing && document.canEdit,
      tool: tool,
      ink: board.inkOf(tool),
      shape: tool == CanvasTool.shapes ? board.shape : null,
      color: palette.ink(style.color),
      width: style.width,
      viewport: viewport,
      live: liveInk,
      environment: inkEnvironment,
      onStroke: (ink, width, points) {
        final recorded = _downAt ?? document.recordingNow;
        addStrokes(document, [
          for (final part in onPaper(points))
            InkStroke(tool: ink, color: style.color, width: width, points: part, recorded: recorded),
        ]);
      },
      onErase: tool == CanvasTool.lasso ? _lasso : _eraser,
      onPressed: () {
        _downAt = document.recordingNow;
        pressed();
      },
      onToggleEraser: () {
        endEditing();
        board.toggleEraser();
      },
      child: child,
    );
  }

  /// The stroke being drawn and the eraser's ring, over the board.
  Widget livePainter(CanvasPalette palette) => IgnorePointer(
    child: CustomPaint(
      painter: LivePainter(live: liveInk, viewport: viewport, ring: palette.dim, clip: pagesInView),
    ),
  );
}

/// A stroke drawn on the board, as one undo step.
void addStroke(CanvasDocument document, InkStroke stroke) => addStrokes(document, [stroke]);

/// The parts of one stroke (cut at a paper canvas's page edges), as one undo step; none: nothing.
void addStrokes(CanvasDocument document, List<InkStroke> strokes) {
  if (strokes.isEmpty) return;
  document.apply((doc) {
    for (final stroke in strokes) {
      doc = doc.addStroke(stroke)?.doc ?? doc;
    }
    return doc;
  });
}

/// The eraser on a board: the ink within its ring goes, cut out of the strokes it crosses
/// (the Eraser) or with the whole strokes it touches (the Object Eraser); a drawing left empty
/// goes too. One undo step per touch.
class BoardEraser implements InkErase {
  BoardEraser(this._document, this._kind);

  final CanvasDocument Function() _document;
  final EraserKind Function() _kind;

  @override
  void begin() => _document().begin();

  @override
  void at(CanvasPoint point, double radius) {
    final document = _document();
    if (!document.isInteracting) return;
    final doc = document.doc;
    if (doc == null) return;
    final next = switch (_kind()) {
      EraserKind.partial => doc.eraseInk(point, radius),
      EraserKind.stroke => doc.eraseStrokes(point, radius),
    };
    if (next != null) document.update(next);
  }

  @override
  void end({required bool commit}) => commit ? _document().end() : _document().cancel();
}
