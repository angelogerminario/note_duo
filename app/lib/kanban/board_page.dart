import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import 'board_dialogs.dart';
import 'board_edits.dart';
import 'lane_view.dart';

/// A Kanban board on its page, in place of the editor: its name and its numbers of lanes and cards,
/// then its lanes side by side and Add Lane after them (as the plugin has it; a phone's Add Lane in
/// a [PageToolbar]), which scroll sideways, each as wide as the board's `lane-width` (narrower
/// where a lane and a bit of the next wouldn't fit). The board is the note's Markdown as the Kanban
/// plugin writes it (FILE_FORMATS.md "Kanban boards"): each change is an edit of the note's open
/// [document] ([BoardEdits]), one undo step, saved as typing is.
class BoardPage extends StatefulWidget {
  const BoardPage({super.key, required this.document});

  final NoteDocument document;

  @override
  State<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends State<BoardPage> {
  late var _edits = BoardEdits(widget.document);
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(BoardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document != widget.document) _edits = BoardEdits(widget.document);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.document, builder: (context, _) => _board(context, _edits.board));

  Widget _board(BuildContext context, KanbanBoard board) {
    final pad = context.tokens.padding;
    final gap = context.tokens.gap;
    final place = pageNamePlace(context), side = place.side;
    final canEdit = _edits.canEdit;
    final lanes = board.lanes.length, cards = board.cardCount;
    // A phone's Add Lane is in a toolbar at the bottom (or the folded Duo's rail).
    final bar = PageToolbar.shows(context);
    final header = Padding(
      padding: EdgeInsets.fromLTRB(side, place.top, side, pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap / 2,
        children: [
          Text(widget.document.path.stem, style: pageNameStyle(context)),
          Text(
            '${lanes == 1 ? '1 lane' : '$lanes lanes'} · ${cards == 1 ? '1 card' : '$cards cards'}',
            key: const Key('board-count'),
            style: context.text.mutedSm,
          ),
        ],
      ),
    );
    final addLane = FButton(
      key: const Key('board-add-lane'),
      variant: .outline,
      mainAxisSize: .min,
      prefix: const Icon(AppIcons.add),
      onPress: () => showLaneDialog(context, onSave: _edits.addLane),
      child: const Text('Add Lane'),
    );
    final bottom = pad + math.max(MediaQuery.paddingOf(context).bottom, PageToolbar.roomOf(context));
    final page = Column(
      key: const Key('board-page'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // A lane and a bit of the next in view, at most the board's width.
              final width = math.max(200.0, math.min(board.laneWidth, box.maxWidth - side * 2 - 40));
              if (lanes == 0) {
                return Padding(
                  padding: EdgeInsets.only(bottom: bottom),
                  child: EmptyPage(
                    key: const Key('board-empty'),
                    picture: const CatPicture(CatEyes.open),
                    title: 'No lanes',
                    action: canEdit ? addLane : null,
                  ),
                );
              }
              return SingleChildScrollView(
                key: const Key('board-lanes'),
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.fromLTRB(side, 0, side, bottom),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: gap * 1.5,
                  children: [
                    for (var i = 0; i < lanes; i++)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: math.max(0, box.maxHeight - bottom)),
                        child: LaneView(
                          key: ValueKey(('lane', i)),
                          edits: _edits,
                          board: board,
                          index: i,
                          width: width,
                        ),
                      ),
                    if (canEdit && !bar) addLane,
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
    // Without lanes the button is in the page.
    if (!bar || !canEdit || lanes == 0) return page;
    return Stack(
      children: [
        page,
        Positioned.fill(
          child: PageToolbar(
            actions: [
              (
                key: 'board-add-lane',
                icon: AppIcons.add,
                label: 'Add Lane',
                onPress: () => showLaneDialog(context, onSave: _edits.addLane),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
