import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../ink/canvas_palette.dart';
import '../../ink/eraser_panel.dart';
import '../../ink/ink_kinds.dart';
import '../../ink/ink_panel.dart';
import '../../ink/ink_tool.dart';
import '../../surface/toolbar_edge.dart';
import '../recording/canvas_recordings.dart';
import 'board_actions.dart';
import 'canvas_settings_menu.dart';
import 'dot_grid.dart';
import 'selection_page.dart';

/// The board's toolbar, floating on an edge of the board (CANVAS.md §2; the edge and the dragging:
/// `CanvasToolbarDock`), made of the note toolbar's parts: a solid bar of toolbar buttons, pages
/// that swap with the morph; across at the bottom and the top, upright on the sides ([edge]).
///
///   Main:      Select · Pen · Highlighter · Eraser | Text · Note · Web · Group | ⚙  (where it fits)
///              Select · Pen · Highlighter · Eraser | ＋› | ⚙                       (a small board)
///   ＋:        ‹＋ · Text · Note · Web · Group
///   Selection: ‹↖ · Color · the card's own · … | Delete   ([SelectionPage]: while something
///              is selected, in place of the others; ‹ selects none)
///
/// On a phone ([phone], internal 1187: one drawing toolbar for a canvas, paper and a PDF):
///
///   Main:      Select · Lasso · Pen · Highlighter · Shapes · Eraser · ＋› | Undo · Redo
///   ＋:        ‹＋ · Text · Note · Web · Group · Record
///
/// no ⚙: the canvas's settings, Toolbar Position too, are in the page's ⋯ (`CanvasToolbarDock` puts
/// them there).
///
/// The picked tool is lit; the pen and the highlighter show their color under their icon. The pen
/// or highlighter picked has a "›": tapped again, its color and width show in a panel on the
/// board's side of the bar ([InkPanel]), and tapped once more the panel closes. An add on the ＋
/// page goes back to the main page. The ⚙ is the canvas's settings: endless or paper, the pages,
/// the background ([onGrid]), where the bar is ([onEdge]). On a canvas that can't be changed, the
/// bar shows only for a selection (it blooms in and fades away). A bar longer than its room is
/// drawn smaller, never cut.
class CanvasToolbar extends StatefulWidget {
  const CanvasToolbar({
    super.key,
    required this.actions,
    this.edge = ToolbarEdge.bottom,
    this.onEdge,
    this.grid = BoardGrid.dots,
    this.onGrid,
    this.grip,
    this.phone = false,
  });

  final BoardActions actions;
  final ToolbarEdge edge;

  /// An edge picked in the ⚙.
  final ValueChanged<ToolbarEdge>? onEdge;

  /// An endless canvas's background on this device, and one picked in the ⚙.
  final BoardGrid grid;
  final ValueChanged<BoardGrid>? onGrid;

  /// Wraps the bar (not its panel) in what drags it.
  final Widget Function(Widget bar)? grip;

  /// A phone's bar: the adds and Record under ＋, Undo and Redo last, no ⚙.
  final bool phone;

  /// How far the bar keeps from the board's sides.
  static const margin = 16.0;

  /// The length of the longest bar across: a wide board's, with every add and Record.
  static const longest = 12 * _button + 8 + 2 * ToolbarDivider.width + 2 * ToolbarMetrics.inset;
  static const _button = 40.0;

  @override
  State<CanvasToolbar> createState() => _CanvasToolbarState();
}

/// An add button: its key, icon, name and what it does.
typedef _Add = ({String key, IconData icon, String label, VoidCallback run});

class _CanvasToolbarState extends State<CanvasToolbar> {
  BoardActions get actions => widget.actions;

  /// The ＋ page shows (on a narrow board).
  bool _adding = false;

  /// The tool whose panel shows, or showed last (it stays built while it goes).
  CanvasTool _styled = CanvasTool.pen;

  /// The page as last shown: it stays while a bar that shows only for a selection goes.
  Widget _last = const SizedBox.shrink();

  static const _button = CanvasToolbar._button;

  void _go({required bool adding}) {
    if (adding == _adding) return;
    unawaited(context.theme.hapticFeedback.selectionClick());
    setState(() => _adding = adding);
  }

  List<_Add> get _adds => [
    (
      key: 'canvas-add-text',
      icon: FLucideIcons.type,
      label: 'Text Card',
      run: () => actions.newText(actions.viewCenter),
    ),
    if (actions.pickFile != null)
      (key: 'canvas-add-note', icon: AppIcons.note, label: 'Note or File', run: actions.addNote),
    (key: 'canvas-add-link', icon: FLucideIcons.globe, label: 'Web Page', run: actions.addLink),
    (key: 'canvas-add-group', icon: FLucideIcons.squareDashed, label: 'Group', run: actions.commands.group),
  ];

  Axis get _axis => widget.edge.axis;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ListenableBuilder(
      listenable: Listenable.merge([actions.document, actions.board]),
      builder: (context, _) {
        final board = actions.board, edge = widget.edge, across = _axis == Axis.horizontal;
        // Only on the focused side of two: the other side's canvas keeps its bar away.
        final active = ActiveSide.of(context);
        var selection = SelectionPage(actions).pieces();
        if (selection != null) _adding = false;
        // A phone's Undo and Redo after a selection's actions too: the page has no others
        // (internal 1202); not while a card is typed in (the editor's own).
        if (selection != null && widget.phone && board.editing == null && board.labelEditing == null) {
          selection = [...selection, const ToolbarDivider(), ..._history()];
        }
        final adds = _adds;
        // The six tools (a picked one's panel key 8 wider), a divider, the adds, a divider, the
        // ⚙. Folded into "+", the bar is 394 pt long: it fits the 402 pt iPhones.
        final long = (7 + adds.length + (_records ? 1 : 0)) * _button + 8 + 2 * ToolbarDivider.width;
        final length = (across ? box.maxWidth : box.maxHeight) - 2 * ToolbarMetrics.inset;
        final flat = !widget.phone && long <= length;
        final page = selection != null
            ? _selectionPage(selection)
            : !actions.document.canEdit
            ? null
            : _adding && !flat
            ? _addPage(adds)
            : widget.phone
            ? _phonePage()
            : _mainPage(adds, flat: flat);
        if (page != null) _last = page;
        final styling = selection == null ? board.styling : null;
        if (styling != null) _styled = styling;
        // The panel: on the board's side of the bar, as wide as the room beside an upright one.
        final panelRoom = across
            ? box.maxWidth - 2 * ToolbarMetrics.inset
            : box.maxWidth - ToolbarMetrics.height - 8 - 2 * ToolbarMetrics.inset;
        // Keyed: on the top and the left the bar comes first, and a bar being dragged there
        // keeps its gesture.
        final panel = MorphPresence(
          key: const ValueKey('panel'),
          visible: styling != null && active,
          child: Padding(
            padding: switch (edge) {
              ToolbarEdge.bottom => const EdgeInsets.only(bottom: 8),
              ToolbarEdge.top => const EdgeInsets.only(top: 8),
              ToolbarEdge.left => const EdgeInsets.only(left: 8),
              ToolbarEdge.right => const EdgeInsets.only(right: 8),
            },
            child: MorphItem(
              index: 0,
              alignment: edge.alignment,
              child: _styled == CanvasTool.eraser
                  ? EraserPanel(tools: board)
                  : InkPanel(tools: board, tool: _styled, room: panelRoom),
            ),
          ),
        );
        Widget bar = ToolbarPill(
          key: const Key('canvas-toolbar'),
          axis: _axis,
          child: MorphSwitcher(
            alignment: across ? AlignmentDirectional.centerStart : AlignmentDirectional.topCenter,
            child: _last,
          ),
        );
        if (!across) bar = MenuBeside(side: edge.inward, child: bar);
        bar = ConstrainedBox(
          constraints: across
              ? BoxConstraints(maxWidth: box.maxWidth)
              : BoxConstraints(maxHeight: box.maxHeight),
          child: FittedBox(fit: BoxFit.scaleDown, child: bar),
        );
        final shown = MorphPresence(
          key: const ValueKey('bar'),
          visible: page != null && active,
          child: MorphItem(index: 0, alignment: edge.alignment, child: widget.grip?.call(bar) ?? bar),
        );
        return Flex(
          direction: across ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: switch (edge) {
            ToolbarEdge.bottom || ToolbarEdge.right => [panel, shown],
            ToolbarEdge.top || ToolbarEdge.left => [shown, panel],
          },
        );
      },
    ),
  );

  /// The selection's page, keyed by its pieces: another kind of selection (a card, an arrow,
  /// two cards) swaps it with the morph.
  Widget _selectionPage(List<Widget> pieces) => KeyedSubtree(
    key: ValueKey(('selection', _axis, [for (final p in pieces) p.key].join(' '))),
    child: _row(const Key('canvas-selection-bar'), pieces),
  );

  Widget _mainPage(List<_Add> adds, {required bool flat}) => _row(ValueKey(('main', _axis, flat)), [
    ..._tools(),
    const ToolbarDivider(),
    if (flat)
      for (final add in adds) _addButton(add)
    else
      ToolbarButton(
        key: const Key('canvas-add-menu'),
        icon: const Icon(AppIcons.add),
        label: 'Add',
        opens: true,
        onPress: () => _go(adding: true),
      ),
    const ToolbarDivider(),
    if (actions.recordings case final recordings? when _records) _recordButton(recordings),
    Builder(
      builder: (context) => ToolbarButton(
        key: const Key('canvas-settings'),
        icon: const Icon(AppIcons.options),
        label: 'Canvas Settings',
        onPress: () => _settings(context),
      ),
    ),
  ]);

  /// A phone's main page: the tools, ＋, then Undo and Redo (internal 1188 B).
  Widget _phonePage() {
    return _row(ValueKey(('phone', _axis)), [
      ..._tools(),
      ToolbarButton(
        key: const Key('canvas-add-menu'),
        icon: const Icon(AppIcons.add),
        label: 'Add',
        opens: true,
        onPress: () => _go(adding: true),
      ),
      const ToolbarDivider(),
      ..._history(),
    ]);
  }

  /// A phone's Undo and Redo (a wider window's are in the page's top).
  List<Widget> _history() {
    final document = actions.document;
    return [
      ToolbarButton(
        key: const Key('canvas-undo'),
        icon: const Icon(AppIcons.undo),
        label: 'Undo',
        onPress: document.canUndo ? document.undo : null,
      ),
      ToolbarButton(
        key: const Key('canvas-redo'),
        icon: const Icon(AppIcons.redo),
        label: 'Redo',
        onPress: document.canRedo ? document.redo : null,
      ),
    ];
  }

  List<Widget> _tools() => [
    _tool(CanvasTool.select, FLucideIcons.mousePointer2, 'Select'),
    _tool(CanvasTool.lasso, FLucideIcons.lasso, 'Lasso'),
    _tool(CanvasTool.pen, penTypeIcon(actions.board.penType), penTypeName(actions.board.penType)),
    _tool(CanvasTool.marker, FLucideIcons.highlighter, 'Highlighter'),
    _tool(CanvasTool.shapes, shapeIcon(actions.board.shape), 'Shapes'),
    _tool(CanvasTool.eraser, FLucideIcons.eraser, 'Eraser'),
  ];

  /// Whether the bar has the record button: a canvas that can change, with recordings.
  bool get _records => actions.recordings != null && actions.document.canEdit;

  /// Record (the microphone), or stop (a red square) while recording.
  Widget _recordButton(CanvasRecordings recordings) => ListenableBuilder(
    listenable: recordings,
    builder: (context, _) {
      final on = recordings.isRecording;
      return ToolbarButton(
        key: const Key('canvas-record'),
        icon: on ? Icon(FLucideIcons.square, color: context.tokens.named.red) : const Icon(FLucideIcons.mic),
        label: on ? 'Stop Recording' : 'Record',
        onPress: recordings.isBusy
            ? null
            : () => unawaited(on ? recordings.stop() : recordings.start(center: actions.viewCenter)),
      );
    },
  );

  /// The ⚙'s menu ([canvasSettingsMenu]): the canvas's kind and pages, its background, where
  /// the bar is.
  void _settings(BuildContext context) => unawaited(
    showMenuOverlay(
      context: context,
      key: const Key('canvas-settings-menu'),
      menu: canvasSettingsMenu(
        context,
        actions: actions,
        edge: widget.edge,
        onEdge: widget.onEdge,
        grid: widget.grid,
        onGrid: widget.onGrid,
      ),
    ),
  );

  Widget _addPage(List<_Add> adds) => _row(ValueKey(('add', _axis)), [
    ToolbarBackChip(
      key: const Key('canvas-add-back'),
      icon: const Icon(AppIcons.add),
      onPress: () => _go(adding: false),
    ),
    for (final add in adds)
      _addButton(
        add,
        then: () {
          if (mounted) _go(adding: false);
        },
      ),
    // A phone's Record is under ＋ (internal 1187); Stop is the recordings' bar's.
    if (widget.phone)
      if (actions.recordings case final recordings? when _records && !recordings.isRecording)
        _addButton(
          (
            key: 'canvas-record',
            icon: FLucideIcons.mic,
            label: 'Record',
            run: () => unawaited(recordings.start(center: actions.viewCenter)),
          ),
          then: () {
            if (mounted) _go(adding: false);
          },
        ),
  ]);

  /// A page's row (a column in an upright bar), each piece moving on its own when pages swap.
  Widget _row(Key key, List<Widget> pieces) => Flex(
    key: key,
    direction: _axis,
    mainAxisSize: MainAxisSize.min,
    children: [for (final (i, piece) in pieces.indexed) MorphItem(index: i, child: piece)],
  );

  Widget _addButton(_Add add, {VoidCallback? then}) => ToolbarButton(
    key: Key(add.key),
    icon: Icon(add.icon),
    label: add.label,
    onPress: () {
      add.run();
      then?.call();
    },
  );

  /// A tool's button, lit while it is picked; the picked pen, highlighter, Shapes or eraser,
  /// tapped again, opens or closes its panel.
  Widget _tool(CanvasTool tool, IconData icon, String label) {
    final board = actions.board, active = board.tool == tool, inks = tool.inks;
    final panels = inks || tool == CanvasTool.eraser;
    final color = board.styleOf(tool).color;
    return ToolbarButton(
      key: Key('canvas-tool-${tool.name}'),
      icon: inks
          ? InkToolIcon(
              icon,
              color == null ? null : CanvasPalette.of(context).ink(color),
              opacity: tool == CanvasTool.marker ? 0.6 : 1,
            )
          : Icon(icon),
      label: label,
      lit: active,
      opens: active && panels,
      onPress: () {
        if (active && panels) {
          board.styling = board.styling == tool ? null : tool;
        } else {
          actions.commands.selectTool(tool);
        }
      },
    );
  }
}
