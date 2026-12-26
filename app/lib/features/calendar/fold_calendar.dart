import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'covered_view.dart';
import 'day_strip.dart';
import 'event_detail.dart';
import 'fold_geometry.dart';
import 'fold_grid.dart';
import 'fold_pagers.dart';
import 'open_tile.dart';
import 'time_grid.dart';
import 'week_places.dart';

/// The calendar on top, a phone's and with room's: a strip of days in forui's line-calendar
/// look, scrolling freely ([DayStrip]), over the app's grabber. A pull on it (or a tap on the
/// grabber) opens it into the month ([MonthPager]), a push folds it, a release springing on from
/// the finger's speed. While it moves, one grid of tiles ([MorphGrid]) is the strip, the month
/// and every step between: each day's tile grows into its cell, its dots into its events. The
/// view under it, [below], is pushed down (laid out once at the strip's room) and, the month
/// open, stays in sight under it, stepped back; a tap on it folds the month.
///
/// With room the strip is a line of plain days over Week (what they hold is there, once): Month's tab
/// unfolds it too. A to-do dropped on a day of Week moves there ([WeekPlaces]).
class FoldCalendar extends StatefulWidget {
  const FoldCalendar({super.key, required this.phone, required this.below});

  final bool phone;
  final Widget below;

  /// Nearly no bounce (the fold can't open past its room).
  static final spring = SpringDescription.withDurationAndBounce(duration: Motion.sheet, bounce: 0.08);
  static const _tolerance = Tolerance(distance: 0.0005, velocity: 0.005);

  /// The grabber's band under the strip.
  static const grabberBand = 22.0;

  /// The strip's middle column: the picked day's (over Week's columns its week stands on them).
  static const middle = 3;

  /// The tiles' sizes from their text (forui's line calendar's; with room the page's), scaled as the
  /// system's text is.
  static TileSpec specOf(BuildContext context, {required bool phone}) {
    if (!phone) {
      final plain = context.text.mutedSm;
      final line = MediaQuery.textScalerOf(context).scale(plain.fontSize!) * 1.2;
      final widest = [
        for (final n in MorphGrid.names(context)) textWidth(context, n, plain),
      ].reduce(math.max);
      return TileSpec(
        phone: false,
        label: line,
        date: line,
        labelWidth: widest.ceilToDouble(),
        least: context.isTouch ? 44 : 0,
      );
    }
    final style = context.theme.lineCalendarStyle, scale = MediaQuery.textScalerOf(context);
    final fallback = DefaultTextStyle.of(context).style.fontSize ?? 14;
    double size(TextStyle s) => scale.scale(s.fontSize ?? fallback) * (s.height ?? 1);
    return TileSpec(
      phone: phone,
      label: size(style.weekdayTextStyle.resolve({})),
      date: size(style.dateTextStyle.resolve({})),
    );
  }

  @override
  State<FoldCalendar> createState() => _FoldCalendarState();
}

class _FoldCalendarState extends State<FoldCalendar> with TickerProviderStateMixin {
  /// 0 the strip, 1 the month.
  late final _t = AnimationController.unbounded(vsync: this);

  /// 1 while the strip stands over Week's columns (with room).
  late final _aligned = AnimationController(vsync: this);

  late Fold _fold;
  double _goal = 0, _alignedGoal = 0, _room = 0, _width = 0, _pulled = 0;
  bool _dragging = false;
  late TileSpec _spec;

  /// The month and its row the grid folds onto while it moves, and how many days off its
  /// columns its row stands in the strip ([FoldMorph.lead]; null at rest).
  ({DateTime month, int row, double lead})? _moving;

  /// The strip: the Monday on the first column at its start, and the days scrolled from it (a
  /// new strip begins there).
  late DateTime _stripBase;
  double _stripDays = 0;

  /// Each landing starts the pagers afresh on the day (and month) the fold ended on.
  int _landings = 0;

  /// The day "New" is open beside (with room), and the popovers' tap group.
  DateTime? _creating;
  final _group = Object();

  double get _header => widget.phone ? 24 : 30;
  double get _pad => context.tokens.gap * 0.5;

  bool _alignedOf(CalState state) => !widget.phone && state.wideUnder == CalView.week;

  @override
  void initState() {
    super.initState();
    final state = CalScope.read(context);
    _fold = state.foldOf(wide: !widget.phone);
    _t.value = _goal = _fold == Fold.full ? 1 : 0;
    _stripBase = mondayOf(state.day);
    _aligned.value = _alignedGoal = _alignedOf(state) ? 1 : 0;
    // The picked day in the strip's middle (over Week's columns, its week on them).
    _stripDays = _alignedGoal == 1 ? 0 : (state.day.weekday - 1 - FoldCalendar.middle).toDouble();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = CalScope.of(context), fold = state.foldOf(wide: !widget.phone);
    if (fold != _fold) {
      _fold = fold;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _springTo(_fold == Fold.full ? 1 : 0);
      });
    }
    final aligned = _alignedOf(state) ? 1.0 : 0.0;
    if (aligned != _alignedGoal) {
      _alignedGoal = aligned;
      _go(_aligned, aligned);
    }
  }

  void _go(AnimationController part, double to) {
    final over = context.glide;
    over == Duration.zero ? part.value = to : part.animateTo(to, duration: over, curve: Motion.ease);
  }

  @override
  void dispose() {
    _t.dispose();
    _aligned.dispose();
    super.dispose();
  }

  /// How many weeks of square days the open month is tall: five weeks' days a little taller
  /// than wide, six weeks' a little wider (internal 1101).
  static const squareWeeks = 5.5;

  /// The open month's height: its weekdays over [squareWeeks] of days about as tall as wide, the view
  /// under it showing below. A day of six weeks holds two lines (its first event, "+N") and is never
  /// shorter than the strip's tile it grows from; all the room where there is less.
  double get _full {
    final s = _spec, column = (_width - 2 * s.monthEdge) / 7;
    final least = math.max(s.stripHeight, s.pillsTop + 2 * s.pill + s.pillGap) + s.monthGap;
    return math.min(_room, _header + math.max(squareWeeks * column, 6 * least));
  }

  FoldFrame get _frame => FoldFrame(
    width: _width,
    full: _full,
    header: _header,
    spec: _spec,
    pad: _pad,
    gutter: TimeGrid.gutter,
    aligned: _aligned.value,
  );

  FoldMorph get _morph => _frame.of(_moving!.month, _moving!.row, lead: _moving!.lead);

  // The fold.

  /// The strip or the month gives way to the grid. Folding the strip: the week most in view
  /// (its picked day's month, else the month of most of its days) opens round it, from where
  /// the strip stands: each day seen travels to its cell. Folding the month: into a strip with
  /// the picked day in its middle when it is in the month shown, else today, else its first
  /// (nothing picked); over Week's columns, onto its week.
  void _takeOff() {
    if (_moving != null) return;
    final state = CalScope.read(context);
    var day = state.day;
    if (_t.value < 0.5) {
      final w = (_stripDays / 7).round(), monday = addDays(_stripBase, 7 * w);
      final picked = !day.isBefore(monday) && day.isBefore(addDays(monday, 7));
      final month = picked ? DateTime(day.year, day.month) : monthOfWeek(monday);
      state.showMonth(month);
      setState(() {
        _creating = null;
        _moving = (month: month, row: weekRowOf(month, monday), lead: 7.0 * w - _stripDays);
      });
      return;
    }
    // Nothing picked: the strip scrolls freely, it needn't show the picked day.
    final month = state.month, weeks = monthWeeks(month), i = daysBetween(weeks.first, day);
    if (i < 0 || i >= weeks.rows * 7) {
      final today = state.today;
      day = today.year == month.year && today.month == month.month ? today : month;
    }
    // Over Week's columns (or on the way there, as Week folds the month): onto its week.
    final lead = _alignedGoal == 1 ? 0.0 : (FoldCalendar.middle - (day.weekday - 1)).toDouble();
    setState(() {
      _creating = null;
      _moving = (month: month, row: weekRowOf(month, day), lead: lead);
    });
  }

  /// Folded, the strip begins again where the grid left its row.
  void _land() {
    _t.value = _goal;
    final m = _moving;
    if (m == null) return;
    setState(() {
      if (_goal == 0) {
        _stripBase = addDays(monthWeeks(m.month).first, 7 * m.row);
        _stripDays = -m.lead;
      }
      _moving = null;
      _landings++;
    });
  }

  /// [velocity]: in folds a second.
  void _springTo(double goal, {double velocity = 0}) {
    _goal = goal;
    if (_room == 0 || ((_t.value - goal).abs() < 0.001 && !_t.isAnimating)) {
      _t.stop();
      return _land();
    }
    _takeOff();
    if (context.reduceMotion) {
      _t.stop();
      return _land();
    }
    _t
        .animateWith(
          SpringSimulation(FoldCalendar.spring, _t.value, goal, velocity, tolerance: FoldCalendar._tolerance),
        )
        .whenCompleteOrCancel(() {
          if (mounted && !_dragging && !_t.isAnimating) _land();
        });
  }

  void _setFold(Fold fold) {
    _fold = fold;
    CalScope.read(context).setFold(fold, wide: !widget.phone);
  }

  void _toggle() {
    _setFold(_fold == Fold.full ? Fold.strip : Fold.full);
    _springTo(_fold == Fold.full ? 1 : 0);
  }

  /// The box's end follows the finger.
  void _dragStart(DragStartDetails _) {
    _dragging = true;
    _t.stop();
    _takeOff();
    _pulled = _morph.heightAt(_t.value.clamp(0.0, 1.0));
  }

  void _dragUpdate(DragUpdateDetails d) {
    final m = _morph;
    _pulled = (_pulled + d.delta.dy).clamp(m.heightAt(0), m.heightAt(1));
    _t.value = m.tAt(_pulled);
  }

  void _dragEnd(DragEndDetails d) {
    _dragging = false;
    final m = _morph, t = _t.value.clamp(0.0, 1.0), v = d.primaryVelocity ?? 0;
    final fold = FoldMorph.settle(m.openness(t), v);
    if (fold != _fold) _setFold(fold);
    _springTo(fold == Fold.full ? 1 : 0, velocity: v / m.slope(t));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _room =
          box.maxHeight - FoldCalendar.grabberBand - context.hairline - MediaQuery.paddingOf(context).bottom;
      _width = box.maxWidth;
      _spec = FoldCalendar.specOf(context, phone: widget.phone);
      final taps = OpenTaps(
        phone: widget.phone,
        groupId: _group,
        creating: _creating,
        onCreating: (d) => setState(() => _creating = d),
      );
      final grabber = GestureDetector(
        key: const Key('month-toggle'),
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        child: Semantics(
          button: true,
          label: _fold == Fold.full ? 'Fold the Month' : 'Show the Month',
          child: const Center(child: Grabber()),
        ),
      );
      return AnimatedBuilder(
        animation: Listenable.merge([_t, _aligned]),
        builder: (context, _) => _layout(context, box, taps, grabber),
      );
    },
  );

  Widget _layout(BuildContext context, BoxConstraints box, OpenTaps taps, Widget grabber) {
    final state = CalScope.of(context), colors = context.theme.colors, frame = _frame;
    final shade = context.tokens.revealShade;
    final t = _t.value.clamp(0.0, 1.0), open = _t.value >= 0.5;
    final moving = _moving,
        morph = moving == null ? null : frame.of(moving.month, moving.row, lead: moving.lead);
    final h = morph?.heightAt(t) ?? (open ? frame.full : frame.strip);
    const band = FoldCalendar.grabberBand;
    final line = context.hairline;
    final deck = h + band + line, folded = frame.strip + band + line;
    final covered = _fold == Fold.full && open && moving == null;
    final Widget content = switch (moving) {
      final m? => IgnorePointer(
        child: MorphGrid(month: m.month, frame: frame, row: m.row, t: t, lead: m.lead),
      ),
      null when open => Stack(
        children: [
          ...MorphGrid.weekdays(context, frame.of(state.month, 0), 1),
          Positioned.fill(
            child: DetailPlace(
              name: 'fold',
              child: MonthPager(key: ValueKey(_landings), frame: frame, taps: taps),
            ),
          ),
        ],
      ),
      null => DayStrip(
        key: ValueKey(_landings),
        frame: frame,
        base: _stripBase,
        initial: _stripDays,
        taps: taps,
        onScroll: (days) => _stripDays = days,
      ),
    };
    final calendar = GestureDetector(
      onVerticalDragStart: _dragStart,
      onVerticalDragUpdate: _dragUpdate,
      onVerticalDragEnd: _dragEnd,
      child: DecoratedBox(
        // Opening, it lies over the view under it: a shadow along its end.
        decoration: BoxDecoration(
          color: colors.background,
          boxShadow: [
            if (t > 0)
              BoxShadow(
                color: shade.withValues(alpha: shade.a * math.min(1, t * 4)),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              key: const Key('fold-box'),
              left: 0,
              right: 0,
              top: 0,
              height: h,
              child: ClipRect(child: content),
            ),
            Positioned(left: 0, right: 0, top: h, height: band, child: grabber),
            Positioned(
              left: 0,
              right: 0,
              top: h + band,
              height: line,
              child: ColoredBox(color: colors.border),
            ),
          ],
        ),
      ),
    );
    return ClipRect(
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: folded,
            height: box.maxHeight - folded,
            // Under the month it stays in sight, stepped back (internal 1101: it went at the
            // motion's end); a tap on it folds the month, as on a sheet's backdrop.
            child: GestureDetector(
              key: const Key('month-backdrop'),
              behavior: covered ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
              onTap: covered ? _toggle : null,
              child: CoveredView(t: t, child: widget.below),
            ),
          ),
          Positioned(left: 0, right: 0, top: 0, height: deck, child: calendar),
          if (!widget.phone && !open && moving == null)
            Positioned.fill(
              left: TimeGrid.gutter,
              child: WeekPlaces(taps: taps, names: frame.strip),
            ),
        ],
      ),
    );
  }
}
