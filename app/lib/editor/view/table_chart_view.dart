import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'chart_drawing.dart';
import 'editor_styles.dart';

/// What a chart's menu does to its note.
abstract interface class ChartCommands {
  /// Sets the fence's [settings] (a key → its value; null takes the key away).
  void setChart(Map<String, String?> settings);

  /// The caret into the table, at its first value.
  void editTable();

  /// The chart taken away: the table again.
  void removeChart();
}

/// A table drawn as a chart (internal 1119; FILE_FORMATS.md, "Charts from tables"): a card like
/// the table's, its series' name over the chart, the options' button at its top right (with a
/// [commands]: the note can be changed), a legend under a pie or several series. A tap on it is
/// the editor's: the caret goes into the table (`BlockLine`).
class TableChartView extends StatelessWidget {
  const TableChartView({
    super.key,
    required this.data,
    required this.chart,
    required this.styles,
    this.commands,
  });

  final ChartData data;
  final ChartFence chart;
  final EditorStyles styles;
  final ChartCommands? commands;

  @override
  Widget build(BuildContext context) {
    final e = styles;
    final theme = context.theme;
    final colors = theme.colors;
    final look = ChartLook.of(chart);
    final line = BorderSide(color: colors.border, width: theme.style.borderWidth);
    final title = [for (final s in data.series) s.title].where((t) => t.isNotEmpty).join(' · ');
    final legend = chart['legend']?.toLowerCase() == 'false'
        ? const <({String label, Color color})>[]
        : chartLegend(context, data, look);
    final commands = this.commands;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: e.cardSpace),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.fromBorderSide(line),
          borderRadius: BorderRadius.circular(e.radius),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(e.gap * 1.25, e.gap * 0.5, e.gap * 0.5, e.gap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      look.round || data.series.length < 2 ? title : '',
                      style: e.body.copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (commands != null) _OptionsButton(chart: chart, commands: commands),
                ],
              ),
              SizedBox(height: e.gap / 2),
              Padding(
                padding: EdgeInsets.only(right: e.gap * 0.75),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth.isFinite ? box.maxWidth : 320.0;
                    final height = look.round
                        ? (width * 0.6).clamp(140.0, 220.0)
                        : (width * 0.55).clamp(160.0, 300.0);
                    if (!data.hasValues) {
                      return SizedBox(
                        height: e.gap * 4,
                        child: Center(
                          child: Text(
                            'No numbers in the table to draw.',
                            key: const Key('chart-empty'),
                            style: context.text.mutedSm,
                          ),
                        ),
                      );
                    }
                    return chartBody(context, data, look, chart, height);
                  },
                ),
              ),
              if (legend.isNotEmpty) ...[
                SizedBox(height: e.gap * 0.75),
                Wrap(
                  spacing: e.gap,
                  runSpacing: e.gap / 2,
                  children: [
                    for (final l in legend)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(color: l.color, shape: BoxShape.circle),
                            child: const SizedBox.square(dimension: 8),
                          ),
                          const SizedBox(width: 6),
                          Text(l.label, style: context.text.mutedXs),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionsButton extends StatelessWidget {
  const _OptionsButton({required this.chart, required this.commands});

  final ChartFence chart;
  final ChartCommands commands;

  @override
  Widget build(BuildContext context) => toolbarTip('Chart Options', FButton.icon(
    key: const Key('chart-options'),
    variant: .ghost,
    semanticsLabel: 'Chart Options',
    onPress: () {
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) return;
      showContextMenuBy(context, box.localToGlobal(Offset.zero) & box.size, chartMenu(chart, commands));
    },
    child: const Icon(AppIcons.options),
  ));
}

/// The chart's options (internal 1120): its look, a line's start at zero and smoothness, the
/// table to edit, the chart taken away.
List<FItemGroupMixin> chartMenu(ChartFence chart, ChartCommands run) {
  final look = ChartLook.of(chart);
  final zero = chart.flag('beginAtZero'), smooth = smoothLine(chart);
  return [
    FItemGroup(
      children: [
        for (final l in ChartLook.values)
          MenuAction(
            key: Key('chart-look-${l.name}'),
            icon: l.icon,
            title: l.label,
            checked: l == look,
            onPress: l == look ? () {} : () => run.setChart(l.settings),
          ),
      ],
    ),
    if (look.lined)
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('chart-zero'),
            icon: FLucideIcons.arrowDownToLine,
            title: 'Start at Zero',
            checked: zero,
            onPress: () => run.setChart({'beginAtZero': zero ? null : 'true'}),
          ),
          MenuAction(
            key: const Key('chart-smooth'),
            icon: FLucideIcons.chartSpline,
            title: 'Smooth Line',
            checked: smooth,
            onPress: () => run.setChart({'tension': smooth ? null : '0.4'}),
          ),
        ],
      ),
    FItemGroup(
      children: [
        MenuAction(
          key: const Key('chart-edit'),
          icon: FLucideIcons.table2,
          title: 'Edit Table',
          onPress: run.editTable,
        ),
        MenuAction(
          key: const Key('chart-remove'),
          icon: AppIcons.delete,
          title: 'Remove Chart',
          destructive: true,
          onPress: run.removeChart,
        ),
      ],
    ),
  ];
}
