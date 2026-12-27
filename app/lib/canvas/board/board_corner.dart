import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../design/design.dart';
import '../../surface/board_viewport.dart';
import '../../surface/toolbar_edge.dart';
import '../../surface/toolbar_stand.dart';
import '../../surface/zoom_pill.dart';
import '../document/canvas_document.dart';
import '../recording/canvas_recordings.dart';
import 'board_map.dart';
import 'board_selection.dart';
import 'canvas_toolbar.dart';

/// The board's bottom right corner (CANVAS.md §3): while part of the board is out of view, a
/// small map of it with the view on it ([BoardMap]: a tap or a drag goes there) over Whole
/// Board, which shows all of it; under them, in a wider window, the zoom pill (−, the zoom,
/// +; the zoom clicked fits the board). On a phone it stands over the toolbar at the bottom, beside
/// one up the right side; in a wider window on the toolbar's own line where both fit, else over
/// it. The map is away while a tool draws; all of it while something is typed.
class BoardCorner extends ConsumerWidget {
  const BoardCorner({
    super.key,
    required this.document,
    required this.board,
    required this.viewport,
    required this.size,
    required this.onWhole,
    required this.onSpot,
    required this.onZoom,
    this.recordings,
  });

  final CanvasDocument document;
  final BoardState board;
  final BoardViewport viewport;
  final Size size;

  /// Shows the whole board.
  final VoidCallback onWhole;

  /// Shows a canvas point in the middle: a tap glides there, a drag follows the finger.
  final void Function(Offset world, {required bool gliding}) onSpot;

  /// Zooms by a factor around the middle.
  final ValueChanged<double> onZoom;

  /// Their bar is at the bottom while a phone's toolbar is at the top: the map keeps over it.
  final CanvasRecordings? recordings;

  static const _margin = CanvasToolbar.margin, _gap = 12.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stand = ToolbarStand.of(context, ref), edge = stand.edge, phone = stand.isPhone;
    final safe = MediaQuery.paddingOf(context);
    const bar = ToolbarMetrics.height + _gap;
    // Beside the longest toolbar, on its line.
    final beside = size.width >= CanvasToolbar.longest + 2 * (ZoomPill.width + 2 * _margin);
    final EdgeInsets insets;
    if (phone) {
      final low = PhoneToolbarPlace.lowInset(context);
      insets = EdgeInsets.only(
        right: math.max(_margin, stand.phoneRoom(context).right),
        bottom: edge == ToolbarEdge.bottom ? low + bar : low,
      );
    } else {
      insets =
          safe +
          EdgeInsets.only(
            right: _margin + (edge == ToolbarEdge.right ? bar : 0),
            bottom:
                _margin +
                switch (edge) {
                  ToolbarEdge.bottom when !beside => bar,
                  ToolbarEdge.bottom => (ToolbarMetrics.height - ZoomPill.height) / 2,
                  _ => 0,
                },
          );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([recordings]),
      builder: (context, corner) => Padding(
        padding: phone && edge == ToolbarEdge.top && (recordings?.showsBar ?? false)
            ? insets.copyWith(bottom: safe.bottom + 12 + bar)
            : insets,
        child: corner,
      ),
      child: Align(
        alignment: Alignment.bottomRight,
        child: ListenableBuilder(
          listenable: Listenable.merge([document, board, viewport]),
          builder: (context, _) {
            final doc = document.doc, bounds = doc == null || doc.paper != null ? null : _boundsOf(doc);
            final typing = board.editing != null || board.labelEditing != null || board.typing;
            final free = ActiveSide.of(context) && !typing;
            // Off the toolbar's line, the pen's panel would lie on it.
            final clear = board.styling == null || (!phone && beside);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Appear(
                  visible:
                      free &&
                      board.styling == null &&
                      !board.tool.isDrawing &&
                      bounds != null &&
                      !_allSeen(bounds),
                  alignment: Alignment.bottomRight,
                  child: bounds == null || doc == null
                      ? const SizedBox.shrink()
                      : CornerSurface(
                          child: SizedBox(
                            width: BoardMap.size.width,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                BoardMap(
                                  doc: doc,
                                  bounds: bounds,
                                  viewport: viewport,
                                  view: size,
                                  onSpot: onSpot,
                                ),
                                ColoredBox(
                                  color: context.theme.colors.border,
                                  child: const SizedBox(height: 1, width: double.infinity),
                                ),
                                CornerPart(
                                  key: const Key('board-whole'),
                                  label: 'Whole Board',
                                  height: 36,
                                  onPress: onWhole,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    spacing: 6,
                                    children: [
                                      const Icon(FLucideIcons.maximize, size: 14),
                                      Text('Whole Board', style: context.text.xs.medium),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                if (!phone)
                  Appear(
                    visible: free && clear,
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: _gap),
                      child: ZoomPill(scale: viewport.scale, onZoom: onZoom, onFit: onWhole),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Whether all of [bounds] is on the screen.
  bool _allSeen(CanvasRect bounds) {
    final seen = viewport.visibleWorld(size).inflate(1 / viewport.scale);
    return seen.left <= bounds.left &&
        seen.top <= bounds.top &&
        seen.right >= bounds.right &&
        seen.bottom >= bounds.bottom;
  }

  /// Each canvas's bounds, worked out once (a pan asks each frame).
  static final _bounds = Expando<CanvasRect>();
  static CanvasRect? _boundsOf(CanvasDoc doc) => _bounds[doc] ??= doc.contentBounds;
}
