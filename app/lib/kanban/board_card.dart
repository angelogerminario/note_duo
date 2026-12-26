import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import 'board_colors.dart';

/// A card being dragged: the card, its lane's place and its own.
class CardDrag {
  const CardDrag(this.card, this.lane, this.index);

  final KanbanCard card;
  final int lane, index;
}

/// What a card's menu does.
typedef CardActions = ({
  VoidCallback edit,
  void Function(bool checked) check,
  void Function(int lane) moveTo,
  VoidCallback archive,
  VoidCallback delete,
});

/// A card on the board: its Markdown drawn as the editor draws it away from the caret, a check
/// before it when done ([checkbox]: the board's own check box, which a tap checks). A tap edits
/// it; a long press (a mouse: at once) drags it to another place, a hold that doesn't move (a
/// right click) shows its menu. Without [actions], it only shows.
class BoardCardTile extends StatefulWidget {
  const BoardCardTile({
    super.key,
    required this.drag,
    required this.checked,
    required this.checkbox,
    required this.lanes,
    required this.actions,
  });

  final CardDrag drag;
  final bool checked, checkbox;

  /// The board's lanes' titles, for Move To.
  final List<String> lanes;
  final CardActions? actions;

  @override
  State<BoardCardTile> createState() => _BoardCardTileState();
}

class _BoardCardTileState extends State<BoardCardTile> {
  EdgeDraggingAutoScroller? _scroller;

  /// Where the card is held, around the pointer: the scroller asks again after each step.
  Rect _held = Rect.zero;
  Offset _pointer = Offset.zero;
  double _travel = 0;

  @override
  void dispose() {
    _ended();
    super.dispose();
  }

  /// The board scrolls sideways while the card is held near its left or right edge.
  void _dragged(DragUpdateDetails d) {
    _travel += d.delta.distance;
    final board = Scrollable.maybeOf(context, axis: Axis.horizontal);
    if (board == null) return;
    _scroller ??= EdgeDraggingAutoScroller(
      board,
      velocityScalar: 30,
      onScrollViewScrolled: () => _scroller?.startAutoScrollIfNecessary(_held),
    );
    final reach = 48 * context.tokens.scaling;
    _held = Rect.fromCenter(center: d.globalPosition, width: reach * 2, height: 1);
    _scroller!.startAutoScrollIfNecessary(_held);
  }

  /// Forgets the scroller too: its step in flight ends by asking for the next, stopped or not.
  void _ended() {
    _scroller?.stopAutoScroll();
    _scroller = null;
  }

  void _stayed(List<FItemGroupMixin> menu) {
    if (mounted && _travel < 8) showContextMenu(context, _pointer, menu);
  }

  List<FItemGroupMixin> _menu(CardActions a) {
    final here = widget.drag.lane;
    return [
      FItemGroup(
        children: [
          MenuAction(key: const Key('board-card-edit'), icon: AppIcons.edit, title: 'Edit…', onPress: a.edit),
          MenuAction(
            key: const Key('board-card-check'),
            icon: widget.checked ? FLucideIcons.circle : FLucideIcons.circleCheck,
            title: widget.checked ? 'Mark as Not Done' : 'Mark as Done',
            onPress: () => a.check(!widget.checked),
          ),
        ],
      ),
      if (widget.lanes.length > 1)
        FItemGroup(
          children: [
            for (final (i, title) in widget.lanes.indexed)
              if (i != here)
                MenuAction(
                  key: ValueKey('board-card-move-$i'),
                  icon: i < here ? FLucideIcons.arrowLeft : FLucideIcons.arrowRight,
                  title: 'Move to “${title.replaceAll('\n', ' ')}”',
                  onPress: () => a.moveTo(i),
                ),
          ],
        ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('board-card-archive'),
            icon: FLucideIcons.archive,
            title: 'Archive',
            onPress: a.archive,
          ),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('board-card-delete'),
            icon: AppIcons.delete,
            title: 'Delete',
            destructive: true,
            onPress: a.delete,
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _tile(context, box.maxWidth));

  Widget _tile(BuildContext context, double width) {
    final card = _CardBody(
      text: widget.drag.card.text,
      checked: widget.checked,
      checkbox: widget.checkbox,
      onCheck: widget.actions == null ? null : (v) => widget.actions!.check(v),
    );
    final actions = widget.actions;
    if (actions == null) return card;
    final tappable = FTappable(
      key: ValueKey('board-card-${widget.drag.lane}-${widget.drag.index}'),
      onPress: actions.edit,
      child: card,
    );
    final menu = _menu(actions);
    final feedback = _Lifted(width: width, child: card);
    final dimmed = Opacity(opacity: 0.35, child: card);
    final touch = context.isTouch;
    if (!touch) {
      return AppContextMenu(
        menu: menu,
        child: Draggable<CardDrag>(
          data: widget.drag,
          feedback: feedback,
          childWhenDragging: dimmed,
          onDragUpdate: _dragged,
          onDragEnd: (_) => _ended(),
          child: tappable,
        ),
      );
    }
    return AppContextMenu(
      menu: menu,
      longPress: false,
      child: Listener(
        onPointerDown: (e) => _pointer = e.position,
        child: LongPressDraggable<CardDrag>(
          data: widget.drag,
          feedback: feedback,
          childWhenDragging: dimmed,
          hapticFeedbackOnStart: true,
          onDragStarted: () => _travel = 0,
          onDragUpdate: _dragged,
          onDragEnd: (_) => _ended(),
          // A hold that doesn't move: the menu (the card's own lane takes the drop, unmoved).
          onDragCompleted: () => _stayed(menu),
          onDraggableCanceled: (_, _) => _stayed(menu),
          child: tappable,
        ),
      ),
    );
  }
}

/// The card's face: a sheet with its text, a check before it when done.
class _CardBody extends StatefulWidget {
  const _CardBody({required this.text, required this.checked, required this.checkbox, required this.onCheck});

  final String text;
  final bool checked, checkbox;
  final ValueChanged<bool>? onCheck;

  @override
  State<_CardBody> createState() => _CardBodyState();
}

class _CardBodyState extends State<_CardBody> {
  /// The mouse is over it.
  var _over = false;

  @override
  Widget build(BuildContext context) {
    final _CardBody(:text, :checked, :checkbox, :onCheck) = widget;
    final theme = context.theme;
    final colors = theme.colors, board = boardColors(colors);
    final scaling = context.tokens.scaling;
    final mark = checkbox
        ? FCheckbox(value: checked, onChange: onCheck)
        : checked
        ? Icon(FLucideIcons.circleCheck, size: 16 * scaling, color: colors.primary)
        : null;
    final words = MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * 0.9)),
      child: NoteBlocksView(text: text, maxBlocks: 12),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12 * scaling, vertical: 10 * scaling),
        decoration: BoxDecoration(
          color: _over ? colors.muted : board.card,
          borderRadius: theme.style.borderRadius.md,
          border: Border.all(color: board.cardEdge),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8 * scaling,
          children: [
            if (mark != null)
              Padding(
                padding: EdgeInsets.only(top: 3 * scaling),
                child: mark,
              ),
            Expanded(
              child: Opacity(opacity: checked ? 0.6 : 1, child: words),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card lifted by a drag: its face a little turned, with a shadow, as wide as it was.
class _Lifted extends StatelessWidget {
  const _Lifted({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: 0.03,
    child: Container(
      width: width,
      decoration: BoxDecoration(
        borderRadius: context.theme.style.borderRadius.md,
        boxShadow: context.tokens.windowShadow,
      ),
      child: child,
    ),
  );
}
