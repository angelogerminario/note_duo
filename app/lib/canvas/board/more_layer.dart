import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../design/design.dart';
import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../document/canvas_document.dart';
import 'board_selection.dart';
import 'board_world.dart' show moreDuration;
import 'far_layer.dart';

/// "More" on the foot of each text card with more text than room (CANVAS.md §3): the
/// card shows all its text for now, over what is under it, and Less takes it back; the file isn't
/// touched. The same size on the screen at any zoom; away on a card too small for it, from far,
/// and while a tool draws or something is typed. The board's input takes its taps ([moreAt]), so a drag or a scroll over it is
/// the board's.
class MoreLayer extends StatelessWidget {
  const MoreLayer({
    super.key,
    required this.document,
    required this.board,
    required this.viewport,
    required this.palette,
  });

  final CanvasDocument document;
  final BoardState board;
  final BoardViewport viewport;
  final CanvasPalette palette;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ListenableBuilder(
      listenable: Listenable.merge([document, board, viewport, board.overflow]),
      builder: (context, _) {
        final screen = Offset.zero & box.biggest;
        return Stack(
          children: [
            for (final (node, at) in _places(document, board, viewport))
              if (screen.overlaps(at))
                Positioned.fromRect(
                  key: ValueKey('more-${node.id}'),
                  rect: at,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: board.overflow.isOpen(node.id) ? 'Show Less' : 'Show All',
                    onTap: () => board.overflow.toggle(node.id),
                    child: IgnorePointer(child: ExcludeSemantics(child: _moving(context, node))),
                  ),
                ),
          ],
        );
      },
    ),
  );

  /// The pill at the card's foot while the card grows or shrinks.
  Widget _moving(BuildContext context, CanvasNode node) {
    final extra = board.overflow.extraOf(node);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: extra),
      duration: moreDuration(context),
      curve: Motion.ease,
      builder: (_, now, child) =>
          Transform.translate(offset: Offset(0, (now - extra) * viewport.scale), child: child),
      child: _pill(context, node, open: board.overflow.isOpen(node.id)),
    );
  }

  Widget _pill(BuildContext context, CanvasNode node, {required bool open}) => DecoratedBox(
    decoration: BoxDecoration(
      color: palette.board,
      borderRadius: BorderRadius.all(context.tokens.capsule(_height)),
      border: Border.all(color: palette.color(node.color) ?? palette.cardBorder),
    ),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(open ? FLucideIcons.chevronUp : FLucideIcons.chevronDown, size: 13, color: palette.text),
            Text(open ? 'Less' : 'More', style: context.text.xs.medium.copyWith(color: palette.text)),
          ],
        ),
      ),
    ),
  );
}

const _height = 28.0, _width = 72.0;

/// Where each More is on the screen, the bottom card's first.
Iterable<(CanvasNode, Rect)> _places(
  CanvasDocument document,
  BoardState board,
  BoardViewport viewport,
) sync* {
  final doc = document.doc, overflow = board.overflow;
  if (doc == null || overflow.isEmpty) return;
  if (FarView.at(viewport.scale) > 0) return;
  if (board.tool.isDrawing || board.editing != null || board.labelEditing != null) return;
  for (final n in doc.nodes) {
    if (n.content is! TextContent || !overflow.has(n.id)) continue;
    final f = overflow.frameOf(n);
    // The one selected card's corner and side dot take the finger around them.
    final only = board.selection.count == 1 && board.selection.nodes.contains(n.id) && !board.openAlone;
    if (f.width * viewport.scale < (only ? 220 : _width + 24)) continue;
    if (f.height * viewport.scale < _height * 1.5) continue;
    final foot = viewport.toScreen(Offset(f.right, f.bottom));
    yield (n, Rect.fromLTWH(foot.dx - (only ? 30 : 10) - _width, foot.dy - _height / 2, _width, _height));
  }
}

/// The card whose More is at [at] on the screen, [slop] around it; the top one.
String? moreAt(
  CanvasDocument document,
  BoardState board,
  BoardViewport viewport,
  Offset at, {
  double slop = 0,
}) => _places(document, board, viewport).where((p) => p.$2.inflate(slop).contains(at)).lastOrNull?.$1.id;
