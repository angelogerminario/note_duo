import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'sample_sheet.dart';

/// A sample as large as the picture has room for, up to a point; the same at every text size of the
/// device: it is a picture.
class _Fitted extends StatelessWidget {
  const _Fitted({required this.children});

  static const _width = 330.0, _widest = 440.0;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: EdgeInsets.all(context.tokens.gap * 2),
      child: Center(
        child: SizedBox(
          width: _widest,
          child: FittedBox(
            child: MediaQuery.withNoTextScaling(
              child: SizedBox(
                width: _width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: context.tokens.gap * 1.25,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Two reminders, one after the other coming in.
class NoticesSample extends StatelessWidget {
  const NoticesSample({super.key});

  @override
  Widget build(BuildContext context) => _Fitted(
    children: [
      for (final (i, (title, detail)) in [
        ('Dentist', 'Today, ${context.clock(DateTime(2000, 1, 1, 14, 30))}'),
        ('Call the electrician', 'To-do · Home'),
      ].indexed)
        _Coming(
          place: i,
          child: SampleSheet(
            child: Padding(
              padding: EdgeInsets.all(context.tokens.gap * 1.5),
              child: Row(
                spacing: context.tokens.gap * 1.5,
                children: [
                  const AppMark(size: 38),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, maxLines: 1, style: context.text.sm.semiBold),
                        Text(detail, maxLines: 1, style: context.text.mutedXs),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// A day with events of three calendars.
class CalendarsSample extends StatelessWidget {
  const CalendarsSample({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, gap = tokens.gap, named = tokens.named;
    return _Fitted(
      children: [
        SampleSheet(
          child: Padding(
            padding: EdgeInsets.all(gap * 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                for (final (hour, title, calendar, color) in [
                  (9, 'Team meeting', 'Google', named.blue),
                  (13, 'Lunch with Sam', 'iCloud', named.green),
                  (16, 'Order the tiles', 'Note Duo', context.theme.colors.primary),
                ])
                  _Event(hour: hour, title: title, calendar: calendar, color: color),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Event extends StatelessWidget {
  const _Event({required this.hour, required this.title, required this.calendar, required this.color});

  final int hour;
  final String title, calendar;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, gap = tokens.gap;
    return Row(
      spacing: gap,
      children: [
        SizedBox(
          width: 52 * tokens.scaling,
          child: Text(context.hour(hour), maxLines: 1, style: context.text.mutedXs),
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.alphaBlend(color.withValues(alpha: 0.16), context.theme.colors.card),
              borderRadius: BorderRadius.all(tokens.corner(6)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gap * 1.25, vertical: gap * 0.75),
              child: Row(
                spacing: gap,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.xs.semiBold,
                    ),
                  ),
                  Text(calendar, style: context.text.mutedXs),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// [child] rising into place, the one at [place] after those before it.
class _Coming extends StatelessWidget {
  const _Coming({required this.place, required this.child});

  final int place;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final whole = Motion.slow + const Duration(milliseconds: 180) * place;
    final from = 1 - Motion.slow.inMilliseconds / whole.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: context.motion(whole),
      builder: (context, t, child) {
        final own = ((t - from) / (1 - from)).clamp(0.0, 1.0);
        return Opacity(
          opacity: Motion.ease.transform(own),
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - Motion.spring.transform(own))),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
