import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../ink/canvas_palette.dart';
import '../../ink/color_dot.dart';
import 'board_actions.dart';
import 'board_commands.dart';

/// The board toolbar's page while something is selected (CANVAS.md §2: always in the same place, in
/// reach of a thumb): "‹" and the Select tool's icon (back to the tools: selects none); color; a
/// card's own actions (edit, rename, open, use page, open in browser); an arrow's direction and
/// label; align; group; more (duplicate, copy, cut, order, zoom); delete. While a card or a label
/// is edited: done and delete. On a canvas that can't be changed, only what changes nothing. The
/// toolbar's items change to these in place, with its morph, not a second bar.
class SelectionPage {
  const SelectionPage(this.actions);

  final BoardActions actions;

  /// The page's pieces for the selection; null when it has none (nothing selected).
  List<Widget>? pieces() {
    final document = actions.document, board = actions.board;
    final doc = document.doc;
    final s = board.selection;
    if (s.isEmpty || doc == null) return null;
    final editable = document.canEdit;
    final typing = board.editing != null || board.labelEditing != null;
    final card = typing ? const <Widget>[] : _cardActions(editable);
    if (!editable && !typing && card.isEmpty) return null;
    return [
      if (typing)
        _button('canvas-done', FLucideIcons.check, 'Done', actions.endEditing)
      else ...[
        ToolbarBackChip(
          key: const Key('canvas-selection-back'),
          icon: const Icon(FLucideIcons.mousePointer2),
          onPress: board.clear,
        ),
        if (editable) _menu('canvas-color', ColorDot(selectionColorOf(doc, s)), 'Color', _colorMenu),
        ...card,
        if (editable) ...[
          if (s.edges.isNotEmpty)
            _menu(
              'canvas-direction',
              Icon(_directionIcon(directionOf(doc, s.edges))),
              'Direction',
              _directionMenu,
            ),
          if (s.edges.length == 1 && s.count == 1)
            _button(
              'canvas-label',
              FLucideIcons.textCursorInput,
              'Label',
              () => actions.editLabel((id: s.edges.single, group: false)),
            ),
          if (s.nodes.length + s.strokes.length > 1)
            _menu('canvas-align', const Icon(FLucideIcons.alignStartVertical), 'Align', _alignMenu),
          if (s.nodes.isNotEmpty || s.strokes.isNotEmpty) ...[
            _button('canvas-group', FLucideIcons.squareDashed, 'Group', actions.commands.group),
            _menu('canvas-more', const Icon(AppIcons.more), 'More', _moreMenu),
          ],
        ],
      ],
      if (editable) ...[
        const ToolbarDivider(key: ValueKey('canvas-delete-divider')),
        _button('canvas-delete', AppIcons.delete, 'Delete', actions.commands.delete),
      ],
    ];
  }

  /// The one selected card's own actions.
  List<Widget> _cardActions(bool editable) {
    final node = actions.commands.selectedNode;
    if (node == null) return const [];
    final id = node.id;
    void edit() => actions.edit(id);
    return switch (node.content) {
      TextContent() => [if (editable) _button('canvas-edit', AppIcons.edit, 'Edit', edit)],
      FileContent(:final path) => [
        if (VaultPath(path).kind == VaultItemKind.note)
          _button('canvas-edit', AppIcons.edit, 'Edit', edit),
        // A recording plays on its board, its writing following.
        if (VaultPath(path).kind == VaultItemKind.audio && actions.recordings != null)
          _button('canvas-play', FLucideIcons.play, 'Play', () => unawaited(actions.recordings!.play(id))),
        if (actions.openFile != null)
          _button('canvas-open', AppIcons.openInApp, 'Open', () => actions.open(node)),
      ],
      LinkContent() => [
        _button('canvas-open-browser', FLucideIcons.compass, 'Open in Browser', () => actions.open(node)),
      ],
      GroupContent() when editable => [
        _button(
          'canvas-rename',
          FLucideIcons.textCursorInput,
          'Rename',
          () => actions.editLabel((id: id, group: true)),
        ),
      ],
      _ => const [],
    };
  }

  Widget _button(String key, IconData icon, String label, VoidCallback onPressed) =>
      ToolbarButton(key: Key(key), icon: Icon(icon), label: label, onPress: onPressed);

  /// A button opening the menu [items] builds, anchored to it.
  Widget _menu(
    String key,
    Widget icon,
    String label,
    List<FItemGroupMixin> Function(BuildContext context) items,
  ) => Builder(
    key: ValueKey('$key menu'),
    builder: (context) => ToolbarButton(
      key: Key(key),
      icon: icon,
      label: label,
      onPress: () => unawaited(showMenuOverlay(context: context, menu: items(context))),
    ),
  );

  List<FItemGroupMixin> _colorMenu(BuildContext context) {
    final palette = CanvasPalette.of(context);
    final colors = selectionColors(actions.document.doc!, actions.board.selection);
    final all = colors.length == 1;
    return [
      FItemGroup(
        children: [
          _item(
            'color-none',
            const Icon(FLucideIcons.circleSlash),
            'No color',
            () => actions.commands.setColor(null),
            checked: all && colors.single == null,
          ),
          for (final (i, name) in _colorNames.indexed)
            _item(
              'color-${i + 1}',
              ColorDot(CanvasColor.preset(i + 1), palette: palette),
              name,
              () => actions.commands.setColor(CanvasColor.preset(i + 1)),
              checked: all && colors.single == CanvasColor.preset(i + 1).raw,
            ),
        ],
      ),
    ];
  }

  static const _colorNames = ['Red', 'Orange', 'Yellow', 'Green', 'Cyan', 'Purple'];

  List<FItemGroupMixin> _directionMenu(BuildContext _) => [
    FItemGroup(
      children: [
        for (final d in CanvasEdgeDirection.values)
          _item(
            'direction-${d.name}',
            Icon(_directionIcon(d)),
            _directionName(d),
            () => actions.commands.setDirection(d),
          ),
      ],
    ),
  ];

  List<FItemGroupMixin> _alignMenu(BuildContext _) => [
    FItemGroup(
      children: [
        for (final (a, icon, name) in _alignments)
          _item('align-${a.name}', Icon(icon), name, () => actions.commands.align(a)),
      ],
    ),
  ];

  static const _alignments = [
    (CanvasAlignment.left, FLucideIcons.alignStartVertical, 'Left'),
    (CanvasAlignment.centerX, FLucideIcons.alignCenterVertical, 'Center'),
    (CanvasAlignment.right, FLucideIcons.alignEndVertical, 'Right'),
    (CanvasAlignment.top, FLucideIcons.alignStartHorizontal, 'Top'),
    (CanvasAlignment.centerY, FLucideIcons.alignCenterHorizontal, 'Middle'),
    (CanvasAlignment.bottom, FLucideIcons.alignEndHorizontal, 'Bottom'),
  ];

  List<FItemGroupMixin> _moreMenu(BuildContext _) => [
    FItemGroup(
      children: [
        _item('more-duplicate', const Icon(FLucideIcons.copyPlus), 'Duplicate', actions.commands.duplicate),
        _item('more-copy', const Icon(AppIcons.copy), 'Copy', () => unawaited(actions.commands.copy())),
        _item('more-cut', const Icon(AppIcons.cut), 'Cut', () => unawaited(actions.commands.cut())),
      ],
    ),
    FItemGroup(
      children: [
        _item(
          'more-front',
          const Icon(FLucideIcons.bringToFront),
          'Bring to Front',
          actions.commands.toFront,
        ),
        _item('more-back', const Icon(FLucideIcons.sendToBack), 'Send to Back', actions.commands.toBack),
      ],
    ),
    FItemGroup(
      children: [
        _item(
          'more-zoom',
          const Icon(FLucideIcons.scan),
          'Zoom to Selection',
          actions.commands.zoomToSelection,
        ),
      ],
    ),
  ];

  MenuAction _item(String key, Widget leading, String label, VoidCallback run, {bool checked = false}) =>
      MenuAction(key: Key(key), leading: leading, title: label, onPress: run, checked: checked);
}

IconData _directionIcon(CanvasEdgeDirection? d) => switch (d) {
  CanvasEdgeDirection.none => FLucideIcons.minus,
  CanvasEdgeDirection.backward => FLucideIcons.arrowLeft,
  CanvasEdgeDirection.both => FLucideIcons.arrowLeftRight,
  CanvasEdgeDirection.forward || null => FLucideIcons.arrowRight,
};

String _directionName(CanvasEdgeDirection d) => switch (d) {
  CanvasEdgeDirection.none => 'No arrowheads',
  CanvasEdgeDirection.forward => 'One way',
  CanvasEdgeDirection.backward => 'Reversed',
  CanvasEdgeDirection.both => 'Both ways',
};

/// A color as a dot; none: an empty ring.
