import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'editor_bar.dart';
import 'table_menu.dart';

/// A table's button: a menu it opens by itself, or what it runs.
typedef TableTool = ({
  IconData icon,
  String label,
  List<FItemGroupMixin> Function()? menu,
  VoidCallback? run,
  bool lit,
  bool destructive,
});

/// The table buttons for the caret's cell in [table]: its row's and its column's menus, the column's
/// alignment, the chart ([chartable], or [charted] already), delete. One set, in two places: a page
/// of the toolbar on a phone (`ToolbarDoor.table`), over the table in a wide window ([TableBar]).
/// [commands] gives the table as it is when a button is pressed.
List<TableTool> tableToolsOf(
  TableText table,
  (int, int) cell,
  TableCommands? Function() commands, {
  required bool chartable,
  required bool charted,
}) {
  TableTool tool(
    IconData icon,
    String label,
    List<FItemGroupMixin> Function(TableCommands run, int row, int column) menu, {
    bool destructive = false,
  }) => (
    icon: icon,
    label: label,
    menu: () {
      final run = commands(), at = run?.headCell;
      return run == null || at == null ? const [] : menu(run, at.$1, at.$2);
    },
    run: null,
    lit: false,
    destructive: destructive,
  );
  return [
    tool(FLucideIcons.betweenHorizontalEnd, 'Row', (run, row, column) => tableRowTools(row, column, run)),
    tool(
      FLucideIcons.betweenVerticalEnd,
      'Column',
      (run, row, column) => tableColumnTools(run.table.edits, row, column, run),
    ),
    tool(
      switch (table.table.alignments[cell.$2]) {
        TableAlignment.center => FLucideIcons.alignCenter,
        TableAlignment.right => FLucideIcons.alignRight,
        _ => FLucideIcons.alignLeft,
      },
      'Align',
      (run, row, column) => [tableAlignments(run.table.edits, column, run)],
    ),
    if (chartable || charted)
      (
        icon: FLucideIcons.chartColumn,
        label: 'Chart',
        menu: null,
        run: () => commands()?.chart(),
        lit: charted,
        destructive: false,
      ),
    tool(
      AppIcons.delete,
      'Delete',
      (run, row, column) => tableDeleteTools(run.table.edits, row, column, run, whole: !charted),
      destructive: true,
    ),
  ];
}

/// One of [tableToolsOf]: its icon beside its name, with a chevron when it opens a menu; over it on a
/// phone's [bar].
class TableToolButton extends StatelessWidget {
  const TableToolButton({super.key, required this.tool, this.bar});

  final TableTool tool;
  final EditorBar? bar;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, gap = context.tokens.gap;
    void press() {
      if (tool.run case final run?) return run();
      final menu = tool.menu?.call() ?? const [];
      if (menu.isEmpty) return;
      unawaited(bar?.openMenu(context, menu) ?? showMenuOverlay(context: context, menu: menu));
    }

    if (bar != null) {
      return ToolbarNamedButton(
        icon: Icon(tool.icon),
        name: tool.label,
        lit: tool.lit,
        destructive: tool.destructive,
        onPress: press,
      );
    }
    return FTappable(
      semanticsLabel: tool.label,
      selected: tool.lit,
      onPress: press,
      builder: (context, variants, _) {
        final on = variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered);
        final ink = tool.lit
            ? colors.primaryForeground
            : tool.destructive
            ? colors.destructive
            : colors.foreground;
        final icon = Icon(tool.icon, size: 17, color: ink);
        final name = Text(tool.label, maxLines: 1, style: context.text.sm.copyWith(color: ink));
        return AnimatedContainer(
          duration: context.motion(Motion.light),
          height: context.isTouch ? 44 : ToolbarMetrics.buttonHeight,
          padding: EdgeInsets.symmetric(horizontal: gap),
          decoration: ShapeDecoration(
            color: tool.lit
                ? colors.primary
                : on
                ? colors.secondary
                : colors.secondary.withValues(alpha: 0),
            shape: RoundedSuperellipseBorder(borderRadius: ToolbarMetrics.buttonRadius(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap * 0.75,
            children: [
              icon,
              name,
              if (tool.menu != null)
                Icon(
                  FLucideIcons.chevronDown,
                  size: 13,
                  color: tool.destructive ? ink : colors.mutedForeground,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The table buttons floating just over the table while the caret is in it ([visible]), in a wide
/// window. Under the table when there is no room over it; a table taller than the page keeps them at
/// the page's top. Placed as it is painted, from where [table] and [page] are then: it never trails
/// the scrolling.
class TableBar extends StatefulWidget {
  const TableBar({
    super.key,
    required this.visible,
    required this.tools,
    required this.table,
    required this.page,
    required this.moves,
  });

  final bool visible;
  final List<TableTool> tools;

  /// The table's part in view, and the page it scrolls in.
  final RenderBox? Function() table, page;

  /// What moves the table on the screen.
  final Listenable moves;

  @override
  State<TableBar> createState() => _TableBarState();
}

class _TableBarState extends State<TableBar> {
  final _flow = GlobalKey();
  var _tools = const <TableTool>[];

  @override
  Widget build(BuildContext context) {
    if (widget.visible) _tools = widget.tools; // kept while it leaves
    final gap = context.tokens.gap;
    final insets = MediaQuery.paddingOf(context).top;
    return Flow(
      key: _flow,
      clipBehavior: Clip.none,
      delegate: _OverTable(
        table: widget.table,
        page: widget.page,
        space: () => _flow.currentContext?.findRenderObject() as RenderBox?,
        gap: gap,
        top: insets,
        bottom: MediaQuery.viewInsetsOf(context).bottom + gap,
        moves: widget.moves,
      ),
      children: [
        MorphPresence(
          visible: widget.visible,
          child: MorphItem(
            index: 0,
            child: ToolbarPill(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, tool) in _tools.indexed) ...[
                    if (i > 0 && (tool.menu == null || tool.destructive)) const ToolbarDivider(),
                    TableToolButton(key: ValueKey('table-tool ${tool.label}'), tool: tool),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Where [TableBar] goes.
final class _OverTable extends FlowDelegate {
  _OverTable({
    required this.table,
    required this.page,
    required this.space,
    required this.gap,
    required this.top,
    required this.bottom,
    required this.moves,
  }) : super(repaint: moves);

  final RenderBox? Function() table, page, space;
  final double gap, top, bottom;
  final Listenable moves;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final table = this.table(), page = this.page(), space = this.space(), bar = context.getChildSize(0);
    if (table == null || page == null || space == null || bar == null || bar.isEmpty) return;
    Rect rectOf(RenderBox box) => MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    ).shift(-space.localToGlobal(Offset.zero));
    final t = rectOf(table), p = rectOf(page);
    final first = p.top + top + gap, last = p.bottom - bottom - bar.height;
    if (t.bottom < first + bar.height || t.top > last + bar.height) return; // out of view
    final over = t.top - bar.height - gap * 1.5;
    final under = t.bottom + gap * 5; // clear of its "+" strip
    final y = over >= first
        ? over
        : under <= last
        ? under
        : first;
    final x = (t.center.dx - bar.width / 2).clamp(p.left + gap, double.infinity);
    // Narrower than its buttons (a slim pane): shrunk to fit.
    final scale = ((p.width - 2 * gap) / bar.width).clamp(0.1, 1.0);
    final left = scale < 1 ? p.left + gap : (x + bar.width > p.right - gap ? p.right - gap - bar.width : x);
    context.paintChild(
      0,
      transform: Matrix4.translationValues(left, y, 0)..scaleByDouble(scale, scale, 1, 1),
    );
  }

  @override
  bool shouldRepaint(_OverTable old) => true;
}
