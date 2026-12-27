import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart' show FileContent, TextContent;

import '../../design/design.dart';
import '../../editor/editor.dart' show toolbarEdges;
import '../../services/services.dart';
import '../../surface/toolbar_dock.dart';
import '../../surface/toolbar_edge.dart';
import '../../surface/toolbar_stand.dart';
import 'board_actions.dart';
import 'canvas_settings_menu.dart';
import 'canvas_toolbar.dart';
import 'dot_grid.dart';

/// The canvas's toolbar on its edge of the board ([ToolbarDock]): [CanvasToolbar.margin] in from it and
/// the safe area, on a phone where a phone's bars go ([ToolbarStand.phoneInsets]). While a card is
/// typed in or the pen's hex field is, it keeps above the keyboard and the note's toolbar; on a side, it
/// centers in the room above them.
///
/// A phone's bar has no ⚙: the canvas's settings are in the page's ⋯ ([BoardActions.pageMenu]).
class CanvasToolbarDock extends ConsumerStatefulWidget {
  const CanvasToolbarDock({super.key, required this.actions});

  final BoardActions actions;

  @override
  ConsumerState<CanvasToolbarDock> createState() => _CanvasToolbarDockState();
}

class _CanvasToolbarDockState extends ConsumerState<CanvasToolbarDock> {
  BoardActions get actions => widget.actions;

  @override
  void dispose() {
    actions.pageMenu?.clear(this);
    super.dispose();
  }

  /// The canvas's settings in a phone's ⋯ ([canvasSettingsMenu]).
  List<FItemGroupMixin> _menu(BuildContext context, BoardGrid grid, ToolbarStand stand) => [
    FItemGroup(
      children: [
        MenuSubmenu(
          key: const Key('canvas-settings'),
          title: 'Canvas Settings',
          icon: AppIcons.options,
          submenu: canvasSettingsMenu(
            context,
            actions: actions,
            edge: stand.edge,
            onEdge: (edge) => stand.keep(ref, edge),
            grid: grid,
            onGrid: _saveGrid,
          ),
        ),
      ],
    ),
  ];

  void _saveGrid(BoardGrid grid) =>
      unawaited(ref.read(devicePreferencesProvider.notifier).set(BoardGrid.preference, grid));

  /// Whether the card [id] is typed in the note editor (a text card, a note), whose toolbar
  /// then sits at the board's bottom; a web card being used has none.
  bool _typedInNote(String? id) {
    final content = id == null ? null : actions.document.doc?.node(id)?.content;
    return content is TextContent || content is FileContent;
  }

  /// How far the bar keeps up from the board's bottom on [edge], over the keyboard and a phone's
  /// toolbar on it. [margin]: what it keeps anyway.
  double _lift(ToolbarEdge edge, MediaQueryData media, double margin) {
    final board = actions.board, typed = _typedInNote(board.editing);
    final keyboard = math.max(0.0, media.viewInsets.bottom - media.padding.bottom);
    return switch (edge) {
      // While a card is edited a phone's toolbar is at the board's bottom: the bar goes 8 pt
      // over it, so Done and Delete stay in reach (with the keyboard up both are under it). The
      // pen's hex field typed in: over the keyboard.
      ToolbarEdge.bottom =>
        typed
            ? math.max(0, toolbarEdges(context).bottom + 8 - margin)
            : board.typing
            ? math.max(0.0, keyboard + 8 - margin)
            : 0,
      ToolbarEdge.top => 0,
      ToolbarEdge.left || ToolbarEdge.right =>
        typed
            ? keyboard + toolbarEdges(context).bottom
            : board.typing
            ? keyboard
            : 0,
    };
  }

  /// What the bar on [edge] keeps free around it.
  EdgeInsets _insets(BuildContext context, ToolbarStand stand, ToolbarEdge edge) {
    final media = MediaQuery.of(context), phone = stand.isPhone;
    final m = phone ? PhoneBar.margin : CanvasToolbar.margin;
    final base = phone ? stand.phoneInsets(context, edge) : media.padding + EdgeInsets.all(m);
    final lift = _lift(edge, media, m);
    // Under the strip of the card typed in, across the board's top in a wide window.
    final strip = _typedInNote(actions.board.editing) ? toolbarEdges(context).top : 0.0;
    return base.copyWith(
      top: base.top + strip,
      bottom: lift == 0 ? base.bottom : m + media.padding.bottom + lift,
    );
  }

  @override
  Widget build(BuildContext context) {
    final stand = ToolbarStand.of(context, ref);
    final grid = ref.watch(BoardGrid.preference.provider);
    if (stand.isPhone) {
      actions.pageMenu?.set(this, (context) => _menu(context, grid, stand));
    } else {
      actions.pageMenu?.clear(this);
    }
    return ListenableBuilder(
      listenable: Listenable.merge([actions.board, actions.document]),
      builder: (context, _) => ToolbarDock(
        stand: stand,
        insets: (edge) => _insets(context, stand, edge),
        onEdge: (edge) => stand.keep(ref, edge),
        onDrag: () => actions.board.styling = null,
        builder: (context, edge, grip) => CanvasToolbar(
          actions: actions,
          edge: edge,
          onEdge: (edge) => stand.keep(ref, edge),
          grid: grid,
          onGrid: _saveGrid,
          phone: stand.isPhone,
          grip: grip,
        ),
      ),
    );
  }
}
