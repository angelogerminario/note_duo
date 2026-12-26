import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import 'board_card.dart';
import 'board_card_sheet.dart';
import 'board_colors.dart';
import 'board_dialogs.dart';
import 'board_edits.dart';

/// A lane of the board: its title, a button for its menu (Rename, Move Left, Move Right, Delete),
/// its number of cards (against its most, ` (N)`, red past it) and a + adding a card before the
/// others; its cards, which scroll; Add Card, after them. A card dragged over it shows where it would
/// go, and lands there; the cards scroll while it is held near their top or bottom.
class LaneView extends StatefulWidget {
  const LaneView({
    super.key,
    required this.edits,
    required this.board,
    required this.index,
    required this.width,
  });

  final BoardEdits edits;
  final KanbanBoard board;
  final int index;
  final double width;

  @override
  State<LaneView> createState() => _LaneViewState();
}

class _LaneViewState extends State<LaneView> {
  /// Where the card dragged over the lane would go, among the cards shown, or null.
  int? _hover;
  final _keys = <GlobalKey>[];
  ScrollableState? _cards;
  EdgeDraggingAutoScroller? _scroller;

  /// Where the dragged card is held, around the pointer: the scroller asks again after each step.
  Rect _held = Rect.zero;

  KanbanLane get _lane => widget.board.lanes[widget.index];

  double get _gap => context.tokens.gap;

  @override
  void dispose() {
    _stopScroll();
    super.dispose();
  }

  /// Where a card held at [pointer] goes among the cards shown: before the first whose middle
  /// is below it (the gap shown for it left out).
  int _indexAt(Offset pointer) {
    final cards = _lane.cards;
    for (var i = 0; i < cards.length && i < _keys.length; i++) {
      final box = _keys[i].currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      var middle = box.localToGlobal(Offset.zero).dy + box.size.height / 2;
      if (_hover case final h? when i >= h) middle -= _placeHeight + _gap;
      if (pointer.dy < middle) return i;
    }
    return cards.length;
  }

  double get _placeHeight => 44 * context.tokens.scaling;

  /// [index] among the cards shown, where [drag] wouldn't move: no gap.
  bool _staysAt(CardDrag drag, int index) =>
      drag.lane == widget.index && (index == drag.index || index == drag.index + 1);

  void _moved(DragTargetDetails<CardDrag> d) {
    final at = _indexAt(d.offset);
    final hover = _staysAt(d.data, at) ? null : at;
    if (hover != _hover) setState(() => _hover = hover);
    if (_cards case final cards?) {
      _scroller ??= EdgeDraggingAutoScroller(
        cards,
        velocityScalar: 30,
        onScrollViewScrolled: () => _scroller?.startAutoScrollIfNecessary(_held),
      );
      _held = Rect.fromCenter(center: d.offset, width: 1, height: 96 * context.tokens.scaling);
      _scroller!.startAutoScrollIfNecessary(_held);
    }
  }

  /// Forgets the scroller too: its step in flight ends by asking for the next, stopped or not.
  void _stopScroll() {
    _scroller?.stopAutoScroll();
    _scroller = null;
  }

  void _left() {
    _stopScroll();
    if (_hover != null) setState(() => _hover = null);
  }

  void _dropped(DragTargetDetails<CardDrag> d) {
    final at = _indexAt(d.offset);
    _left();
    final drag = d.data;
    if (_staysAt(drag, at)) return;
    widget.edits.moveCard(drag.card, _lane, drag.lane == widget.index && at > drag.index ? at - 1 : at);
  }

  CardActions _actions(KanbanCard card) {
    final edits = widget.edits;
    return (
      edit: () => openBoardCard(context, text: card.text, onSave: (text) => edits.editCard(card, text)),
      check: (checked) => edits.checkCard(card, checked),
      moveTo: (lane) {
        final to = widget.board.lanes[lane];
        edits.moveCard(card, to, widget.board.prepends ? 0 : to.cards.length);
      },
      archive: () => edits.archiveCard(card),
      delete: () => _delete(card),
    );
  }

  /// Deletes [card]; a notice puts it back in the lane.
  void _delete(KanbanCard card) {
    final edits = widget.edits, lane = _lane;
    final before = edits.text, place = lane.cards.indexOf(card);
    edits.deleteCard(card);
    if (edits.text == before) return;
    offerPutBack(
      Notices.of(context),
      edits.document,
      message: 'Card deleted',
      key: const Key('board-card-deleted'),
      putBack: (text) =>
          restoreKanbanCard(text, lane: lane.title, index: place, source: card.range.of(before)),
    );
  }

  List<FItemGroupMixin> _menu() {
    final edits = widget.edits, lane = _lane, i = widget.index;
    final count = widget.board.lanes.length;
    return [
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('board-lane-rename'),
            icon: AppIcons.rename,
            title: 'Rename…',
            onPress: () =>
                showLaneDialog(context, title: lane.title, onSave: (t) => edits.renameLane(lane, t)),
          ),
          MenuAction(
            key: const Key('board-lane-left'),
            icon: FLucideIcons.arrowLeft,
            title: 'Move Left',
            onPress: i == 0 ? null : () => edits.moveLane(lane, i - 1),
          ),
          MenuAction(
            key: const Key('board-lane-right'),
            icon: FLucideIcons.arrowRight,
            title: 'Move Right',
            onPress: i == count - 1 ? null : () => edits.moveLane(lane, i + 1),
          ),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('board-lane-delete'),
            icon: AppIcons.delete,
            title: lane.cards.isEmpty ? 'Delete' : 'Delete…',
            destructive: true,
            onPress: () => confirmDeleteLane(
              context,
              lane.title.replaceAll('\n', ' '),
              lane.cards.length,
              () => edits.deleteLane(lane),
            ),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, board = boardColors(colors);
    final scaling = context.tokens.scaling;
    final gap = _gap;
    final lane = _lane;
    final edits = widget.edits;
    final canEdit = edits.canEdit;
    final text = edits.text;
    while (_keys.length < lane.cards.length) {
      _keys.add(GlobalKey());
    }
    final over = lane.maxItems > 0 && lane.cards.length > lane.maxItems;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(gap / 2, gap, gap / 2, 0),
      child: Row(
        spacing: gap,
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _LaneTitle(
                key: ValueKey('board-lane-menu-${widget.index}'),
                title: lane.title,
                menu: canEdit ? _menu : null,
              ),
            ),
          ),
          Text(
            lane.maxItems > 0 ? '${lane.cards.length}/${lane.maxItems}' : '${lane.cards.length}',
            key: ValueKey('board-lane-count-${widget.index}'),
            style: context.text.mutedXs.copyWith(color: over ? colors.destructive : null),
          ),
          if (canEdit)
            toolbarTip('Add Card at the Top', FButton.icon(
              key: ValueKey('board-add-first-${widget.index}'),
              variant: .ghost,
              size: .sm,
              semanticsLabel: 'Add Card at the Top',
              onPress: () =>
                  openBoardCard(context, onSave: (text) => edits.addCard(lane, text, first: true)),
              child: const Icon(AppIcons.add),
            ))
          else
            SizedBox(height: 32 * scaling),
        ],
      ),
    );
    final place = Container(
      key: const Key('board-drop-place'),
      height: _placeHeight,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.08),
        borderRadius: context.theme.style.borderRadius.md,
        border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
      ),
    );
    final titles = [for (final l in widget.board.lanes) l.title];
    final cards = [
      for (final (i, card) in lane.cards.indexed) ...[
        if (_hover == i) place,
        KeyedSubtree(
          key: _keys[i],
          child: BoardCardTile(
            drag: CardDrag(card, widget.index, i),
            checked: card.checkedIn(text),
            checkbox: widget.board.showsCheckboxes,
            lanes: titles,
            actions: canEdit ? _actions(card) : null,
          ),
        ),
      ],
      if (_hover == lane.cards.length) place,
    ];
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(gap),
            child: Builder(
              builder: (context) {
                _cards = Scrollable.maybeOf(context);
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: cards);
              },
            ),
          ),
        ),
        if (canEdit)
          Padding(
            padding: EdgeInsets.fromLTRB(gap, 0, gap, gap),
            child: FButton(
              key: ValueKey('board-add-card-${widget.index}'),
              variant: .ghost,
              size: .sm,
              mainAxisSize: .max,
              mainAxisAlignment: .start,
              prefix: const Icon(AppIcons.add),
              onPress: () => openBoardCard(context, onSave: (text) => edits.addCard(lane, text)),
              child: const Text('Add Card'),
            ),
          ),
      ],
    );
    return DragTarget<CardDrag>(
      onWillAcceptWithDetails: (_) => canEdit,
      onMove: _moved,
      onLeave: (_) => _left(),
      onAcceptWithDetails: _dropped,
      builder: (context, candidates, _) => AnimatedContainer(
        key: ValueKey('board-lane-${widget.index}'),
        duration: context.motion(Motion.light),
        width: widget.width,
        decoration: BoxDecoration(
          color: board.lane,
          borderRadius: context.theme.style.borderRadius.lg,
          border: Border.all(
            color: candidates.isEmpty ? board.laneEdge : colors.primary.withValues(alpha: 0.5),
          ),
        ),
        child: column,
      ),
    );
  }
}

/// A lane's name: a tap opens its [menu] under it, a chevron after the name says so. Without
/// [menu] (a note that can't be written) only the name.
class _LaneTitle extends StatelessWidget {
  const _LaneTitle({super.key, required this.title, required this.menu});

  final String title;
  final List<FItemGroupMixin> Function()? menu;

  /// The menu under the name, from its start (a context menu stands a little after its place).
  void _open(BuildContext context, List<FItemGroupMixin> menu) {
    final box = context.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(Offset.zero);
    unawaited(
      showContextMenuBy(context, Rect.fromLTWH(at.dx - context.tokens.gap, at.dy, 0, box.size.height), menu),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, gap = context.tokens.gap;
    final name = Text(title, style: context.text.sm.semiBold, maxLines: 2, overflow: TextOverflow.ellipsis);
    Widget box({required bool lit, required Widget child}) => Container(
      constraints: BoxConstraints(minHeight: 32 * context.tokens.scaling),
      padding: EdgeInsets.symmetric(horizontal: gap, vertical: gap / 4),
      decoration: BoxDecoration(
        color: lit ? colors.foreground.withValues(alpha: 0.08) : null,
        borderRadius: context.theme.style.borderRadius.md,
      ),
      child: child,
    );
    final menu = this.menu;
    if (menu == null) {
      return box(
        lit: false,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          heightFactor: 1,
          child: name,
        ),
      );
    }
    return FTappable(
      semanticsLabel: '$title, lane menu',
      onPress: () => _open(context, menu()),
      builder: (context, variants, child) => box(
        lit: variants.contains(FTappableVariant.hovered) || variants.contains(FTappableVariant.pressed),
        child: child!,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: gap / 2,
        children: [
          Flexible(child: name),
          Icon(FLucideIcons.chevronDown, size: 14 * context.tokens.scaling, color: colors.mutedForeground),
        ],
      ),
    );
  }
}
