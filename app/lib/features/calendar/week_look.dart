// Week with room, plain: the days' lines through the all-day row and the hours, a line an hour, the
// hours in the quiet grey. On kalender, as `time_grid.dart`.
import 'package:flutter/widgets.dart';
import 'package:kalender/kalender.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'time_grid.dart';
import 'week_link.dart';

/// [child] (kalender's Week) with the hours' names small and grey.
class WeekLook extends StatelessWidget {
  const WeekLook({super.key, required this.child});

  final Widget child;

  static TextStyle small(BuildContext context) => context.text.mutedXs.copyWith(fontSize: 11, height: 1.2);

  @override
  Widget build(BuildContext context) => KalenderTheme(
    data: KalenderThemeData(
      timelineStyle: TimelineStyle(textStyle: small(context)),
      hourLinesStyle: HourLinesStyle(color: context.theme.colors.border),
      daySeparatorStyle: DaySeparatorStyle(color: context.theme.colors.border),
    ),
    child: child,
  );
}

/// The all-day row's name, over the hours', on its first line.
class AllDayWords extends StatelessWidget {
  const AllDayWords({super.key, required this.height});

  /// A line of the row.
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: TimeGrid.gutter,
    height: height,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(start: 2, end: 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerEnd,
        child: Text('all day', key: const Key('all-day'), style: WeekLook.small(context)),
      ),
    ),
  );
}

/// The all-day row ([child]) over the days' lines, today's column shaded as under it, and a line at
/// its end. The lines follow the columns as they move.
class AllDayRow extends StatelessWidget {
  const AllDayRow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), colors = context.theme.colors;
    return CustomPaint(
      painter: _Columns(
        first: state.week.first,
        today: daysBetween(WeekLink.epoch, state.today),
        line: colors.border,
        shade: todayShade(context),
        end: context.hairline,
      ),
      child: Padding(padding: const EdgeInsets.only(top: 3), child: child),
    );
  }

  /// Today's column's, in this row and the hours: the days themselves are plain.
  static Color todayShade(BuildContext context) => context.theme.colors.secondary.withValues(alpha: 0.5);
}

class _Columns extends CustomPainter {
  _Columns({
    required this.first,
    required this.today,
    required this.line,
    required this.shade,
    required this.end,
  }) : super(repaint: first);

  final ValueNotifier<double?> first;
  final int today;
  final Color line, shade;
  final double end;

  @override
  void paint(Canvas canvas, Size size) {
    final first = this.first.value;
    final paint = Paint()..color = line;
    if (first != null) {
      const left = TimeGrid.gutter;
      final column = (size.width - left) / 7;
      double at(num day) => left + (day - first) * column;
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(left, 0, size.width, size.height))
        ..drawRect(Rect.fromLTWH(at(today), 0, column, size.height), Paint()..color = shade);
      for (var day = first.ceil(); day <= first + 7; day++) {
        canvas.drawRect(Rect.fromLTWH(at(day), 0, 1, size.height), paint);
      }
      canvas.restore();
    }
    canvas.drawRect(Rect.fromLTWH(0, size.height - end, size.width, end), paint);
  }

  @override
  bool shouldRepaint(_Columns old) =>
      old.first != first || old.today != today || old.line != line || old.shade != shade || old.end != end;
}

/// A line at every whole hour ([HourLinesBuilder]).
Widget wholeHours(BuildContext context, double heightPerMinute, KalenderTimeRange range) =>
    CustomPaint(painter: _Hours(heightPerMinute * 60, context.theme.colors.border), size: Size.infinite);

class _Hours extends CustomPainter {
  const _Hours(this.hour, this.color);

  final double hour;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = hour; y < size.height - 1; y += hour) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_Hours old) => old.hour != hour || old.color != color;
}
