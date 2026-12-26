import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// A diagram's colours, the theme's: soft muted boxes with the theme's borders, its text, quiet
/// lines, and the charts' colours for slices, sections and branches (the tokens' `chartColors`,
/// as a chart made from a table has). Mermaid's own `base` theme takes them as variables. By
/// value: the same colours draw the same picture.
@immutable
final class MermaidLook {
  const MermaidLook._(this.config);

  factory MermaidLook.of(BuildContext context) {
    final colors = context.theme.colors;
    return MermaidLook.from(
      dark: colors.brightness == Brightness.dark,
      page: colors.background,
      text: colors.foreground,
      box: colors.muted,
      line: colors.mutedForeground,
      border: colors.border,
      accent: colors.primary,
      wrong: colors.destructive,
      charts: context.tokens.chartColors,
      onChart: context.tokens.onFill,
    );
  }

  factory MermaidLook.from({
    required bool dark,
    required Color page,
    required Color text,
    required Color box,
    required Color line,
    required Color border,
    required Color accent,
    required Color wrong,
    required List<Color> charts,
    required Color Function(Color fill) onChart,
  }) {
    // On the page, whatever shows through: Mermaid computes with whole colours only.
    String hex(Color c) => _hex(Color.alphaBlend(c, page));
    final soft = hex(Color.lerp(page, box, 0.5)!), note = hex(Color.lerp(page, accent, 0.12)!);
    final onPage = hex(text), quiet = hex(line), edge = hex(border), fill = hex(box), under = hex(page);
    String chart(int i) => hex(charts[i % charts.length]);
    String over(int i) => hex(onChart(Color.alphaBlend(charts[i % charts.length], page)));
    return MermaidLook._(
      jsonEncode({
        'darkMode': dark,
        'background': under,
        for (final key in const ['primary', 'secondary', 'tertiary']) ...{
          '${key}Color': key == 'tertiary' ? soft : fill,
          '${key}TextColor': onPage,
          '${key}BorderColor': edge,
        },
        'textColor': onPage,
        'titleColor': onPage,
        'lineColor': quiet,
        'arrowheadColor': quiet,
        // Flowcharts, classes, states, entities.
        'mainBkg': fill,
        'nodeBorder': edge,
        'nodeTextColor': onPage,
        'clusterBkg': soft,
        'clusterBorder': edge,
        'edgeLabelBackground': under,
        'defaultLinkColor': quiet,
        'classText': onPage,
        'labelColor': onPage,
        'stateBkg': fill,
        'stateLabelColor': onPage,
        'transitionColor': quiet,
        'transitionLabelColor': quiet,
        'specialStateColor': quiet,
        'altBackground': soft,
        'compositeBackground': under,
        'compositeTitleBackground': fill,
        'compositeBorder': edge,
        'attributeBackgroundColorOdd': under,
        'attributeBackgroundColorEven': soft,
        'relationColor': quiet,
        'relationLabelBackground': under,
        'relationLabelColor': quiet,
        'requirementBackground': fill,
        'requirementBorderColor': edge,
        'requirementTextColor': onPage,
        // Sequences.
        'actorBkg': fill,
        'actorBorder': edge,
        'actorTextColor': onPage,
        'actorLineColor': edge,
        'signalColor': quiet,
        'signalTextColor': quiet,
        'labelBoxBkgColor': fill,
        'labelBoxBorderColor': edge,
        'labelTextColor': onPage,
        'loopTextColor': onPage,
        'noteBkgColor': note,
        'noteBorderColor': edge,
        'noteTextColor': onPage,
        'activationBkgColor': fill,
        'activationBorderColor': quiet,
        'sequenceNumberColor': under,
        // Gantt charts.
        'sectionBkgColor': soft,
        'altSectionBkgColor': under,
        'sectionBkgColor2': soft,
        'excludeBkgColor': fill,
        'taskBkgColor': fill,
        'taskBorderColor': edge,
        'taskTextColor': onPage,
        'taskTextDarkColor': onPage,
        'taskTextLightColor': onPage,
        'taskTextOutsideColor': onPage,
        'taskTextClickableColor': onPage,
        'activeTaskBkgColor': note,
        'activeTaskBorderColor': hex(accent),
        'doneTaskBkgColor': soft,
        'doneTaskBorderColor': edge,
        'critBkgColor': hex(Color.lerp(page, wrong, 0.15)!),
        'critBorderColor': hex(wrong),
        'todayLineColor': hex(wrong),
        'gridColor': edge,
        // Pies, with the page's colour between the slices.
        for (var i = 0; i < 12; i++) 'pie${i + 1}': chart(i),
        'pieTitleTextSize': '16px',
        'pieTitleTextColor': onPage,
        'pieSectionTextColor': over(0),
        'pieLegendTextColor': onPage,
        'pieStrokeColor': under,
        'pieStrokeWidth': '3px',
        'pieOuterStrokeWidth': '0px',
        'pieOpacity': '1',
        // Mind maps, timelines, journeys, git graphs.
        for (var i = 0; i < 12; i++) ...{'cScale$i': chart(i), 'cScaleLabel$i': over(i)},
        for (var i = 0; i < 8; i++) ...{
          'fillType$i': i.isEven ? fill : soft,
          'git$i': chart(i),
          'gitInv$i': under,
          'gitBranchLabel$i': over(i),
        },
        'commitLabelColor': onPage,
        'commitLabelBackground': fill,
        'tagLabelColor': onPage,
        'tagLabelBackground': fill,
        'tagLabelBorder': edge,
        // Quadrants and x/y charts.
        for (var i = 1; i <= 4; i++) ...{
          'quadrant${i}Fill': i.isOdd ? fill : soft,
          'quadrant${i}TextFill': onPage,
        },
        'quadrantPointFill': hex(accent),
        'quadrantPointTextFill': onPage,
        'quadrantXAxisTextFill': quiet,
        'quadrantYAxisTextFill': quiet,
        'quadrantInternalBorderStrokeFill': edge,
        'quadrantExternalBorderStrokeFill': edge,
        'quadrantTitleFill': onPage,
        'xyChart': {
          'backgroundColor': under,
          'titleColor': onPage,
          for (final axis in const ['x', 'y']) ...{
            '${axis}AxisTitleColor': quiet,
            '${axis}AxisLabelColor': quiet,
            '${axis}AxisTickColor': edge,
            '${axis}AxisLineColor': edge,
          },
          'plotColorPalette': [for (var i = 0; i < charts.length; i++) chart(i)].join(','),
        },
      }),
    );
  }

  /// Mermaid's theme variables, as JSON.
  final String config;

  static String _hex(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

  @override
  bool operator ==(Object other) => other is MermaidLook && other.config == config;

  @override
  int get hashCode => config.hashCode;
}
