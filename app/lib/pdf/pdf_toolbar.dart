import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart' show CanvasColor;
import 'package:pdf_ink/pdf_ink.dart' show PdfInk;

import '../design/design.dart';
import '../ink/canvas_palette.dart';
import '../ink/color_dot.dart';
import '../ink/eraser_panel.dart';
import '../ink/ink_kinds.dart';
import '../ink/ink_panel.dart';
import '../ink/ink_tool.dart';
import '../surface/toolbar_edge.dart';
import 'pdf_document.dart';
import 'pdf_gestures.dart';
import 'pdf_tools.dart';

/// A PDF's toolbar at an edge of its view (docs/formats/PDF.md), the canvas's bar and
/// panel (CANVAS.md §2):
///
///   Main:      View · Lasso · Pen · Highlighter · Shapes · Eraser | (Undo · Redo |) Done
///   Selection: ‹lasso · Color | Delete   (while the lasso has strokes selected)
///
/// Undo and Redo are a phone's; a wider window has them in the page's top bar.
/// It comes with Write (`PdfReader.onWrite`) and goes with Done. The picked tool is lit; the pen, the
/// highlighter and Shapes, tapped again, show their options in the panel beside the bar ([InkPanel]),
/// the eraser its kinds ([EraserPanel]). Only on the focused side of two. Up a side ([edge]: the one
/// chosen for canvases, or the folded Duo's own) it stands upright.
class PdfToolbar extends StatefulWidget {
  const PdfToolbar({
    super.key,
    required this.document,
    required this.tools,
    required this.page,
    this.edge = ToolbarEdge.bottom,
    this.grip,
  });

  final PdfDocument document;
  final PdfTools tools;

  /// The pages' colors (always light): a recolored stroke's color as written on the white
  /// page, and the dots of the Color menu. The bar itself is in the app's theme.
  final CanvasPalette page;

  /// The edge it stands on: across at the bottom and the top, upright on a side.
  final ToolbarEdge edge;

  /// Wraps the bar (not its panel) in what drags it.
  final Widget Function(Widget bar)? grip;

  /// Its length in a wide window, whatever tool is picked.
  static const length = 7 * 40.0 + 8 + ToolbarDivider.width + 2 * ToolbarMetrics.inset;

  @override
  State<PdfToolbar> createState() => _PdfToolbarState();
}

class _PdfToolbarState extends State<PdfToolbar> {
  PdfTools get tools => widget.tools;
  PdfDocument get document => widget.document;

  /// The tool whose panel shows, or showed last (it stays built while it goes).
  CanvasTool _styled = CanvasTool.pen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ListenableBuilder(
      listenable: Listenable.merge([document, tools]),
      builder: (context, _) {
        final active = ActiveSide.of(context), selection = tools.hasSelection;
        final styling = selection ? null : tools.styling;
        if (styling != null) _styled = styling;
        final edge = widget.edge, across = _axis == Axis.horizontal;
        final room = across
            ? box.maxWidth - 2 * ToolbarMetrics.inset
            : box.maxWidth - ToolbarMetrics.height - 8 - 2 * ToolbarMetrics.inset;
        final panel = MorphPresence(
          key: const ValueKey('panel'),
          visible: styling != null && active,
          child: Padding(
            padding: switch (edge) {
              ToolbarEdge.bottom => const EdgeInsets.only(bottom: 12),
              ToolbarEdge.top => const EdgeInsets.only(top: 12),
              ToolbarEdge.left => const EdgeInsets.only(left: 8),
              ToolbarEdge.right => const EdgeInsets.only(right: 8),
            },
            child: MorphItem(
              index: 0,
              alignment: edge.alignment,
              child: _styled == CanvasTool.eraser
                  ? EraserPanel(tools: tools)
                  : InkPanel(tools: tools, tool: _styled, room: room),
            ),
          ),
        );
        Widget pill = ToolbarPill(
          key: const Key('pdf-toolbar'),
          axis: _axis,
          child: MorphSwitcher(
            alignment: across ? AlignmentDirectional.centerStart : AlignmentDirectional.topCenter,
            child: selection ? _selectionPage() : _mainPage(),
          ),
        );
        if (!across) pill = MenuBeside(side: edge.inward, child: pill);
        final bar = ConstrainedBox(
          constraints: across
              ? BoxConstraints(maxWidth: box.maxWidth)
              : BoxConstraints(maxHeight: box.maxHeight),
          child: FittedBox(fit: BoxFit.scaleDown, child: pill),
        );
        final shown = MorphPresence(
          key: const ValueKey('bar'),
          visible: active,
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

  Axis get _axis => widget.edge.axis;

  Widget _row(Key key, List<Widget> pieces) => Flex(
    key: key,
    direction: _axis,
    mainAxisSize: MainAxisSize.min,
    children: [for (final (i, piece) in pieces.indexed) MorphItem(index: i, child: piece)],
  );

  Widget _mainPage() => _row(ValueKey(('main', _axis)), [
    _tool(CanvasTool.select, FLucideIcons.hand, 'View'),
    _tool(CanvasTool.lasso, FLucideIcons.lasso, 'Lasso'),
    _tool(CanvasTool.pen, penTypeIcon(tools.penType), penTypeName(tools.penType)),
    _tool(CanvasTool.marker, FLucideIcons.highlighter, 'Highlighter'),
    _tool(CanvasTool.shapes, shapeIcon(tools.shape), 'Shapes'),
    _tool(CanvasTool.eraser, FLucideIcons.eraser, 'Eraser'),
    if (_phone) ...[const ToolbarDivider(), ..._history()],
    const ToolbarDivider(key: ValueKey('pdf-done-divider')),
    ToolbarButton(
      key: const Key('pdf-done'),
      icon: const Icon(FLucideIcons.check),
      label: 'Done',
      onPress: tools.read,
    ),
  ]);

  /// A phone's page has no top bar for Undo and Redo.
  bool get _phone => PhoneToolbarPlace.of(context) != null;

  List<Widget> _history() => [
    ToolbarButton(
      key: const Key('pdf-undo'),
      icon: const Icon(AppIcons.undo),
      label: 'Undo',
      onPress: document.canUndo ? document.undo : null,
    ),
    ToolbarButton(
      key: const Key('pdf-redo'),
      icon: const Icon(AppIcons.redo),
      label: 'Redo',
      onPress: document.canRedo ? document.redo : null,
    ),
  ];

  Widget _selectionPage() => _row(ValueKey(('selection', _axis)), [
    ToolbarBackChip(
      key: const Key('pdf-selection-back'),
      icon: const Icon(FLucideIcons.lasso),
      onPress: tools.clearSelection,
    ),
    Builder(
      key: const ValueKey('pdf-color menu'),
      builder: (context) => ToolbarButton(
        key: const Key('pdf-color'),
        icon: ColorDot(_selectionColor()),
        label: 'Color',
        onPress: () => unawaited(showMenuOverlay(context: context, menu: _colorMenu(context))),
      ),
    ),
    const ToolbarDivider(key: ValueKey('pdf-delete-divider')),
    ToolbarButton(
      key: const Key('pdf-delete'),
      icon: const Icon(AppIcons.delete),
      label: 'Delete',
      onPress: () => deleteSelection(document, tools),
    ),
    // Undo and Redo stay at the bar's end with a selection too (internal 1202).
    if (_phone) ...[const ToolbarDivider(), ..._history()],
  ]);

  /// The selected strokes' color when they share one; none otherwise.
  CanvasColor? _selectionColor() {
    String? raw;
    CanvasColor? color;
    var first = true;
    for (final MapEntry(key: page, value: ids) in tools.selected.entries) {
      for (final s in document.inkOn(page) ?? const <PdfInk>[]) {
        if (!ids.contains(s.id)) continue;
        if (first) {
          (raw, color, first) = (s.stroke.color?.raw, s.stroke.color, false);
        } else if (s.stroke.color?.raw != raw) {
          return null;
        }
      }
    }
    return color;
  }

  List<FItemGroupMixin> _colorMenu(BuildContext context) {
    final palette = widget.page;
    void pick(CanvasColor? color) => recolorSelection(document, tools, color, palette.ink(color).toARGB32());
    return [
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('pdf-color-none'),
            leading: ColorDot(null, palette: palette, inks: true),
            title: 'Black',
            onPress: () => pick(null),
          ),
          for (final (i, name) in _colorNames.indexed)
            MenuAction(
              key: Key('pdf-color-${i + 1}'),
              leading: ColorDot(CanvasColor.preset(i + 1), palette: palette),
              title: name,
              onPress: () => pick(CanvasColor.preset(i + 1)),
            ),
        ],
      ),
    ];
  }

  static const _colorNames = ['Red', 'Orange', 'Yellow', 'Green', 'Cyan', 'Purple'];

  /// A tool's button, lit while it is picked; the picked pen, highlighter or Shapes, tapped
  /// again, opens or closes its panel.
  Widget _tool(CanvasTool tool, IconData icon, String label) {
    final active = tools.tool == tool, inks = tool.inks, color = tools.styleOf(tool).color;
    final panels = inks || tool == CanvasTool.eraser;
    return ToolbarButton(
      key: Key('pdf-tool-${tool.name}'),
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
        unawaited(context.theme.hapticFeedback.selectionClick());
        if (active && panels) {
          tools.styling = tools.styling == tool ? null : tool;
        } else {
          tools.tool = tool;
        }
      },
    );
  }
}
