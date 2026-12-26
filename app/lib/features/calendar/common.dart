import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_state.dart';

export '../../planner_data/event_look.dart' show timesWidth;

/// A compact window (a phone's, the folded Duo's, a narrow Split View: the shell's own
/// measure) shows a phone's calendar, the strip of days over Schedule or 3 Days; a regular
/// one the views with room, the sidebar's sections beside.
bool isPhone(BuildContext context) => ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);

/// [color] laid lightly over the background: an event's tint.
Color tint(BuildContext context, Color color, [double alpha = 0.16]) =>
    Color.alphaBlend(color.withValues(alpha: alpha), context.theme.colors.background);

/// Text on [tint]: the colour, darkened toward the text's.
Color ink(BuildContext context, Color color) => Color.lerp(color, context.theme.colors.foreground, 0.35)!;

/// A calendar's round dot.
class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key, this.size = 10});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// "Today · Friday 27 November": the day's words, the accent on today.
class DayHeading extends StatelessWidget {
  const DayHeading(this.day, {super.key, this.style});

  final DateTime day;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), colors = context.theme.colors;
    final near = nearDay(day, state.today);
    return Text.rich(
      TextSpan(
        children: [
          if (near != null)
            TextSpan(
              text: '$near · ',
              style: TextStyle(color: sameDay(day, state.today) ? colors.primary : null),
            ),
          TextSpan(text: longDay(day, thisYear: state.today.year)),
        ],
      ),
      style: style ?? context.text.sm.semiBold,
    );
  }
}

/// The room after a list's last row: a little past it, plus the bottom safe area.
double endRoom(BuildContext context) => context.tokens.padding * 3 + MediaQuery.paddingOf(context).bottom;
