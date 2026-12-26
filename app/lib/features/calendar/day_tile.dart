import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show editTodo;
import 'cal_model.dart';
import 'cal_state.dart';
import 'common.dart';
import 'device_writes.dart';
import 'event_detail.dart';
import 'fold_geometry.dart';

/// What a day holds, in its tile's order: what matters first ([_interest]), as a tile shows only
/// a few. The strip's and the open month's are the same: the one grows into the other.
typedef TileItem = ({String title, Color color, Occurrence? o, Task? task});

List<TileItem> tileItems(BuildContext context, CalBook state, DateTime d) {
  final colors = context.theme.colors, red = context.tokens.named.red;
  final items = <TileItem>[
    for (final o in state.on(d))
      (title: o.event.title, color: state.colorOfEvent(o.event).on(context), o: o, task: null),
    for (final t in state.tasksDue(d))
      if (!t.isDone)
        (title: t.title, color: t.isLate(state.today) ? red : colors.mutedForeground, o: null, task: t),
  ];
  return [
    for (var rank = 0; rank < 5; rank++)
      for (final item in items)
        if (_interest(state, item) == rank) item,
  ];
}

/// All day, then what happens once (or once a year), then a late to-do, then what repeats, then
/// the other to-dos; within each by time.
int _interest(CalBook state, TileItem item) {
  final e = item.o?.event;
  if (e == null) return item.task!.isLate(state.today) ? 2 : 4;
  if (e.allDay) return 0;
  final often =
      e.series != null || (e.repeats && e.repeat != Repeat.yearly) || deviceRepeatLabel(state, e) != null;
  return often ? 3 : 1;
}

/// A day at [t] of the fold (0 the strip, 1 the month), [s0] and [s1] its tile's sizes at each
/// end. One box that grows: forui's line-calendar day (the picked one filled, today shaded with
/// its dot), or with room a plain day (its number, today's on the accent, the picked one's on a
/// grey), into the month's cell (a light tile, the other months' days bare; the picked one
/// ringed, its number on the accent). Its dots stretch into its pills, the pills that had no
/// dot come in as it grows, and the number moves to its badge. [interactive]: the open month's
/// (pills open their details; "+N" and, with room, the number its Day view).
class DayTile extends StatelessWidget {
  const DayTile({
    super.key,
    required this.day,
    required this.month,
    required this.t,
    required this.s0,
    required this.s1,
    required this.spec,
    this.pressed = false,
    this.dropping = false,
    this.interactive = false,
    this.onDayView,
  });

  final DateTime day, month;
  final double t;
  final Size s0, s1;
  final TileSpec spec;
  final bool pressed, dropping, interactive;
  final VoidCallback? onDayView;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), theme = context.theme, colors = theme.colors;
    final picked = sameDay(day, state.day),
        today = sameDay(day, state.today),
        inMonth = day.month == month.month;
    final style = theme.lineCalendarStyle, radius = theme.style.borderRadius.md;
    final variants = {
      if (picked) FLineCalendarItemVariant.selected,
      if (today) FLineCalendarItemVariant.today,
      if (pressed) FLineCalendarItemVariant.pressed,
    };
    final t = this.t.clamp(0.0, 1.0);
    final faint = Color.lerp(colors.background, colors.secondary, 0.55)!;
    final bare = colors.secondary.withValues(alpha: 0), phone = spec.phone;
    final folded = pressed || (phone && today) ? colors.secondary : (phone ? faint : bare);
    final open = today ? colors.secondary : (inMonth ? faint : faint.withValues(alpha: 0));
    // The picked day: its accent, the whole tile folded, shrinks into its number's badge (the
    // number always on it, never on a half-grey).
    final accent = pressed ? colors.hover(colors.primary) : colors.primary;
    final k = picked ? _shrink.transform(t) : t;
    var fill = picked && phone ? open : Color.lerp(folded, open, t)!;
    if (dropping) fill = Color.alphaBlend(colors.primary.withValues(alpha: 0.14), fill);

    // With room the number's badge is there all the way: today's in Week, the picked day's in Month.
    final badge = phone
        ? accent
        : Color.lerp(
            today ? colors.primary : (picked ? colors.secondary : bare),
            picked ? colors.primary : bare,
            t,
          )!;
    final number0 = phone
        ? style.dateTextStyle.resolve(variants)
        : context.text.sm.semiBold.copyWith(height: 1, color: today ? colors.primaryForeground : null);
    final number1 = context.text.sm.semiBold.copyWith(
      height: 1,
      color: picked ? colors.primaryForeground : (inMonth ? colors.foreground : colors.mutedForeground),
    );
    final numberRect = Rect.lerp(spec.numberIn(s0), spec.badgeIn(s1), t)!;
    final items = tileItems(context, state, day);

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: fill,
        shape: RoundedSuperellipseBorder(
          borderRadius: radius,
          side: picked && t > 0
              ? BorderSide(color: colors.primary, width: 1.5 * const Interval(0.25, 1).transform(t))
              : BorderSide.none,
        ),
      ),
      child: ClipRect(
        child: Stack(
          children: [
            if (picked || !phone)
              Positioned.fromRect(
                rect: phone ? Rect.lerp(Offset.zero & Size.lerp(s0, s1, t)!, numberRect, k)! : numberRect,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: badge,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.lerp(radius, theme.style.borderRadius.sm, phone ? k : 1)!,
                    ),
                  ),
                ),
              ),
            Positioned.fromRect(
              rect: numberRect,
              child: Align(
                child: Text(
                  '${day.day}',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle.lerp(number0, number1, t),
                ),
              ),
            ),
            // With room the number opens the day (as Apple's and Google's months do).
            if (interactive && !spec.phone && onDayView != null)
              Positioned.fromRect(
                rect: numberRect,
                child: GestureDetector(
                  key: Key('pill-number-${day.month}-${day.day}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onDayView,
                  child: Semantics(button: true, label: 'Open ${longDay(day)}'),
                ),
              ),
            if (today && (phone || t > 0))
              Positioned(
                top: 6,
                // On a phone "+N" is at the right of the number.
                left: phone ? 6 : null,
                right: phone ? null : 6,
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: phone
                        ? Color.lerp(style.todayIndicatorColor.resolve(variants), colors.foreground, k)
                        : colors.foreground.withValues(alpha: t),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ..._items(context, items, t),
          ],
        ),
      ),
    );
  }

  /// The picked day's accent: from the tile to the badge, quick at first (it follows a pull).
  static const _shrink = Interval(0, 0.7, curve: Curves.easeOutCubic);

  /// A dot into its pill: the dots gather into a column at their pills' places, then each
  /// stretches out to both sides (no staircase, none crossing).
  static Rect stretch(Rect dot, Rect pill, double t) {
    final move = const Interval(0, 0.55, curve: Curves.easeOutCubic).transform(t);
    final grow = const Interval(0.15, 1, curve: Curves.easeInOutCubic).transform(t);
    double lerp(double a, double b, double k) => a + (b - a) * k;
    return Rect.fromCenter(
      center: Offset.lerp(dot.center, pill.center, move)!,
      width: lerp(dot.width, pill.width, grow),
      height: lerp(dot.height, pill.height, grow),
    );
  }

  /// The items: each from its dot to its open pill; those with one end only fading in or out there
  /// (with room, all of them: a plain day has none).
  List<Widget> _items(BuildContext context, List<TileItem> items, double t) {
    final n = items.length, phone = spec.phone;
    final dots = phone ? math.min(n, 3) : 0;
    final room = spec.room(s1.height);
    // With room the last line says how many more; on a phone it stands beside the number.
    final open = n <= room ? n : (phone ? room : math.max(room - 1, 0));
    final out = <Widget>[];
    for (var i = 0; i < n; i++) {
      final r0 = i < dots ? spec.dotIn(s0, i, dots) : null;
      final r1 = i < open ? spec.pillIn(s1, i) : null;
      if (r0 == null && r1 == null) continue;
      final rect = r0 != null && r1 != null ? stretch(r0, r1, t) : (r1 ?? r0)!;
      final opacity = r0 != null && r1 != null
          ? 1.0
          : r1 != null
          ? const Interval(0.4, 1).transform(t)
          : 1 - const Interval(0, 0.4).transform(t);
      if (opacity <= 0) continue;
      final dot = r0 != null ? (r1 == null ? 1.0 : 1 - t) : 0.0;
      final item = items[i];
      Widget pill = MorphPill(
        key: interactive ? Key('pill-${day.month}-${day.day}-${item.title}') : null,
        item: item,
        dot: dot,
        phone: phone,
        width: r1?.width ?? rect.width,
      );
      if (interactive && !phone) {
        pill = item.o != null
            ? DetailAnchor(
                o: item.o!,
                on: day,
                child: _Tap(
                  onTap: (c) => openDetail(c, item.o!, on: day),
                  child: pill,
                ),
              )
            : _Tap(onTap: (c) => editTodo(c, item.task!.todo), child: pill);
      }
      out.add(
        Positioned.fromRect(
          rect: rect,
          child: opacity >= 1 ? pill : Opacity(opacity: opacity, child: pill),
        ),
      );
    }
    final text = context.text.mutedXs.medium.copyWith(height: 1.2);
    if (open < n && t > 0.5) {
      final r = phone ? spec.moreIn(s1) : spec.pillIn(s1, open), more = n - open;
      Widget label = phone
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('+$more', style: context.text.xs2.medium.copyWith(color: text.color, height: 1)),
            )
          : Padding(
              padding: const EdgeInsets.only(left: 2, top: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: Text('+$more more', maxLines: 1, softWrap: false, style: text),
              ),
            );
      if (interactive) {
        label = GestureDetector(
          key: Key('pill-more-${day.month}-${day.day}'),
          behavior: HitTestBehavior.opaque,
          onTap: onDayView,
          child: label,
        );
      }
      out.add(
        Positioned.fromRect(
          rect: r,
          child: Opacity(opacity: const Interval(0.5, 1).transform(t), child: label),
        ),
      );
    }
    return out;
  }
}

/// A pill's tap, with forui's pressed fade; [onTap] gets the pill's own context (its details
/// open beside it).
class _Tap extends StatelessWidget {
  const _Tap({required this.onTap, required this.child});

  final void Function(BuildContext context) onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => FTappable(
    onPress: () => onTap(context),
    builder: (context, variants, child) => AnimatedOpacity(
      duration: context.motion(Motion.light),
      opacity: variants.contains(FTappableVariant.pressed) ? 0.7 : 1,
      child: child,
    ),
    child: child,
  );
}

/// An event or a task in a day's tile, [dot] of the way to a dot (1: the strip's round dot of its
/// colour; 0: the month's pill, a tint of its colour with a bar of it, or a task's empty box,
/// its name cut to fit). Its words are laid out once at the open pill's [width] and only
/// uncovered as the pill grows.
class MorphPill extends StatelessWidget {
  const MorphPill({
    super.key,
    required this.item,
    required this.dot,
    required this.phone,
    required this.width,
  });

  final TileItem item;
  final double dot, width;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, task = item.task != null, color = item.color;
    final solid = task ? (item.color == colors.mutedForeground ? context.tokens.named.gray : color) : color;
    final open = task ? solid.withValues(alpha: 0) : tint(context, color, 0.18);
    final words = 1 - (dot * 2.5).clamp(0.0, 1.0);
    final text = task ? colors.foreground : ink(context, color);
    return LayoutBuilder(
      builder: (context, box) {
        final radius = lerp(phone ? 3 : 5, box.maxHeight / 2, dot);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(open, solid, dot),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: words <= 0
              ? const SizedBox.expand()
              : ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: width,
                    maxWidth: width,
                    child: Opacity(
                      opacity: words,
                      child: Row(
                        children: [
                          if (task)
                            Padding(
                              padding: EdgeInsets.only(left: phone ? 1 : 4, right: phone ? 2 : 5),
                              child: Icon(FLucideIcons.square, size: phone ? 9 : 12, color: color),
                            )
                          else ...[
                            Container(width: phone ? 2 : 3, color: color),
                            SizedBox(width: phone ? 2 : 6),
                          ],
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              softWrap: false,
                              // An "…" would take a letter or two of the few there are.
                              overflow: phone ? TextOverflow.fade : TextOverflow.ellipsis,
                              style: (phone ? context.text.xs2 : context.text.xs.medium).copyWith(
                                color: text,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }

  static double lerp(double a, double b, double t) => a + (b - a) * t;
}
