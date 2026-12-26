import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';

// A table's chart drawn with fl_chart (internal 1119): bars up or across, a line or its area,
// a pie or a doughnut, in the theme's chart colours. Nothing in it takes a touch (fl_chart
// listens only with a touch callback): a tap is the editor's, which puts the caret in the
// table, and a drag scrolls the note.

/// How a chart is drawn, from its fence's settings (FILE_FORMATS.md, "Charts from tables"):
/// the kinds its menu offers.
enum ChartLook {
  bar('Bar', FLucideIcons.chartColumn),
  across('Horizontal Bar', FLucideIcons.chartBar),
  line('Line', FLucideIcons.chartLine),
  area('Area', FLucideIcons.chartArea),
  pie('Pie', FLucideIcons.chartPie),
  doughnut('Doughnut', FLucideIcons.donut);

  const ChartLook(this.label, this.icon);

  final String label;
  final IconData icon;

  static ChartLook of(ChartFence f) => switch (f.type) {
    'line' => f.flag('fill') ? area : line,
    'pie' => pie,
    'doughnut' => doughnut,
    _ => f['indexAxis']?.toLowerCase() == 'y' ? across : bar,
  };

  /// The settings that make this look (the fence's others kept); a pie colours each label.
  Map<String, String?> get settings => {
    'type': switch (this) {
      bar || across => 'bar',
      line || area => 'line',
      pie => 'pie',
      doughnut => 'doughnut',
    },
    'indexAxis': this == across ? 'y' : null,
    'fill': this == area ? 'true' : null,
    'labelColors': round ? 'true' : null,
  };

  bool get round => this == pie || this == doughnut;
  bool get lined => this == line || this == area;
}

/// Whether [f]'s line is drawn smooth (`tension` above 0).
bool smoothLine(ChartFence f) => (double.tryParse(f['tension'] ?? '') ?? 0) > 0;

/// The colours of a chart's series (or a pie's labels), in turn: the theme's (internal 1125).
List<Color> chartPalette(BuildContext context) => context.tokens.chartColors;

/// [v] short, for an axis: `1.2k`, `3.5M`, `12`, `0.25`.
String chartLabel(double v) {
  String trim(double x, int digits) {
    final s = x.toStringAsFixed(digits);
    return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  }

  final a = v.abs();
  if (a >= 1e9) return '${trim(v / 1e9, 1)}B';
  if (a >= 1e6) return '${trim(v / 1e6, 1)}M';
  if (a >= 1e4) return '${trim(v / 1e3, 1)}k';
  return trim(v, a >= 100 ? 0 : 2);
}

/// [data] drawn as [look] in [height], with [f]'s settings.
Widget chartBody(BuildContext context, ChartData data, ChartLook look, ChartFence f, double height) {
  final colors = context.theme.colors;
  final palette = chartPalette(context);
  final axis = context.text.mutedXs;
  final grid = FlGridData(
    drawVerticalLine: false,
    getDrawingHorizontalLine: (_) => FlLine(color: colors.border, strokeWidth: 1),
  );
  final labelEvery = math.max(1, (data.labels.length / 8).ceil());
  Widget bottom(double v, TitleMeta meta) {
    final i = v.round();
    if ((v - i).abs() > 0.01 || i < 0 || i >= data.labels.length || i % labelEvery != 0) {
      return const SizedBox.shrink();
    }
    return SideTitleWidget(
      meta: meta,
      child: Text(data.labels[i], style: axis, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  Widget left(double v, TitleMeta meta) {
    if (v == meta.max && v != meta.min && meta.appliedInterval > 0 && v % meta.appliedInterval != 0) {
      return const SizedBox.shrink(); // the top's odd value: crowds the one under it
    }
    return SideTitleWidget(
      meta: meta,
      child: Text(chartLabel(v), style: axis, maxLines: 1, softWrap: false),
    );
  }

  final titles = FlTitlesData(
    topTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40, getTitlesWidget: left)),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(showTitles: true, reservedSize: 24, interval: 1, getTitlesWidget: bottom),
    ),
  );
  final values = [
    for (final s in data.series)
      for (final v in s.values) ?v,
  ];
  final Widget chart;
  switch (look) {
    case ChartLook.bar || ChartLook.across:
      final count = math.max(1, data.labels.length * data.series.length);
      final width = (240 / count).clamp(6.0, 28.0);
      chart = BarChart(
        BarChartData(
          rotationQuarterTurns: look == ChartLook.across ? 1 : 0,
          barTouchData: BarTouchData(enabled: false, handleBuiltInTouches: false),
          alignment: BarChartAlignment.spaceAround,
          gridData: grid,
          borderData: FlBorderData(show: false),
          titlesData: titles,
          barGroups: [
            for (var i = 0; i < data.labels.length; i++)
              BarChartGroupData(
                x: i,
                barsSpace: 2,
                barRods: [
                  for (var s = 0; s < data.series.length; s++)
                    BarChartRodData(
                      toY: data.series[s].values[i] ?? 0,
                      color: f.flag('labelColors') && data.series.length == 1
                          ? palette[i % palette.length]
                          : palette[s % palette.length],
                      width: width,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(width / 4)),
                    ),
                ],
              ),
          ],
        ),
      );
    case ChartLook.line || ChartLook.area:
      final low = values.isEmpty ? 0.0 : values.reduce(math.min);
      final single = data.labels.length < 2;
      chart = LineChart(
        LineChartData(
          lineTouchData: const LineTouchData(enabled: false, handleBuiltInTouches: false),
          minX: single ? -0.5 : 0,
          maxX: single ? 0.5 : data.labels.length - 1.0,
          minY: f.flag('beginAtZero') && low >= 0 ? 0 : null,
          gridData: grid,
          borderData: FlBorderData(show: false),
          titlesData: titles,
          lineBarsData: [
            for (var s = 0; s < data.series.length; s++)
              LineChartBarData(
                spots: [
                  for (var i = 0; i < data.labels.length; i++)
                    switch (data.series[s].values[i]) {
                      final v? => FlSpot(i.toDouble(), v),
                      null => FlSpot.nullSpot,
                    },
                ],
                isCurved: smoothLine(f),
                preventCurveOverShooting: true,
                color: palette[s % palette.length],
                barWidth: 2.5,
                dotData: FlDotData(show: data.labels.length <= 24),
                belowBarData: BarAreaData(
                  show: look == ChartLook.area,
                  color: palette[s % palette.length].withValues(alpha: 0.2),
                ),
              ),
          ],
        ),
      );
    case ChartLook.pie || ChartLook.doughnut:
      final radius = height / 2 - 4;
      final series = data.series.isEmpty ? null : data.series.first;
      final total = [
        for (final v in series?.values ?? const <double?>[])
          if (v != null && v > 0) v,
      ].fold(0.0, (a, b) => a + b);
      final ring = look == ChartLook.doughnut;
      chart = PieChart(
        PieChartData(
          pieTouchData: PieTouchData(enabled: false),
          sectionsSpace: 2,
          centerSpaceRadius: ring ? radius * 0.5 : 0,
          sections: [
            for (var i = 0; i < (series?.values.length ?? 0); i++)
              if (series!.values[i] case final v? when v > 0)
                PieChartSectionData(
                  value: v,
                  color: palette[i % palette.length],
                  radius: ring ? radius * 0.5 : radius,
                  title: v / total >= 0.06 ? '${(v / total * 100).round()}%' : '',
                  titleStyle: context.text.xs.semiBold.copyWith(
                    color: _readable(palette[i % palette.length], colors.foreground, colors.background),
                  ),
                  titlePositionPercentageOffset: ring ? 0.5 : 0.6,
                ),
          ],
        ),
      );
  }
  return SizedBox(height: height, child: chart);
}

/// Whichever of [a] and [b] stands out more on [fill] (a slice's percentage).
Color _readable(Color fill, Color a, Color b) {
  final l = fill.computeLuminance();
  double contrast(Color c) {
    final m = c.computeLuminance();
    return (math.max(l, m) + 0.05) / (math.min(l, m) + 0.05);
  }

  return contrast(a) >= contrast(b) ? a : b;
}

/// The keys of [data]'s colours: each label's for a pie, each series' when there are several;
/// none for one series of bars or a line (the title names it).
List<({String label, Color color})> chartLegend(BuildContext context, ChartData data, ChartLook look) {
  final palette = chartPalette(context);
  if (look.round) {
    final values = data.series.isEmpty ? const <double?>[] : data.series.first.values;
    return [
      for (var i = 0; i < data.labels.length; i++)
        if ((i < values.length ? values[i] : null) case final v? when v > 0)
          (label: data.labels[i], color: palette[i % palette.length]),
    ];
  }
  if (data.series.length < 2) return const [];
  return [
    for (var s = 0; s < data.series.length; s++)
      (label: data.series[s].title, color: palette[s % palette.length]),
  ];
}
