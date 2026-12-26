import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'day_tile.dart';
import 'fold_calendar.dart';
import 'fold_geometry.dart';
import 'fold_grid.dart';
import 'open_tile.dart';
import 'week_link.dart';
import 'week_scroll.dart';

/// The strip: the days in a row, forui's line calendar's look (with room plain days, "Mon 21"),
/// scrolling freely without end either way (a day a column of the month under it). Only a tap picks
/// a day (with room "New" opens under it too, as beside a day of Month's: `WeekPlaces`); the picked day
/// (by a tap, Today, the sidebar, Schedule) glides to the middle ([FoldCalendar.middle]). Over
/// Week's columns ([FoldFrame.aligned]) its days stand on them and move with them instead
/// ([WeekLink]); a drag on it moves them.
///
/// [base]: the Monday standing on the month's first column at [initial] (days scrolled from
/// it; [FoldCalendar] begins a strip where the fold left it). [onScroll] hears the days
/// scrolled, so a fold can start from where the strip is.
class DayStrip extends StatefulWidget {
  const DayStrip({
    super.key,
    required this.frame,
    required this.base,
    this.initial = 0,
    required this.onScroll,
    required this.taps,
  });

  final OpenTaps taps;
  final FoldFrame frame;
  final DateTime base;
  final double initial;
  final ValueChanged<double> onScroll;

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  late final ScrollController _scroll;
  final _forward = UniqueKey();
  late DateTime _seen;
  late final WeekLink _week;

  /// A column's width at the last build (the strip keeps its days when it changes).
  double? _column;

  FoldMorph get _morph => widget.frame.of(DateTime(widget.base.year, widget.base.month), 0);

  @override
  void initState() {
    super.initState();
    _column = _morph.column(0);
    _scroll = ScrollController(initialScrollOffset: widget.initial * _column!)
      ..addListener(() {
        if (_scroll.positions.length == 1 && _column! > 0) {
          widget.onScroll(_scroll.position.pixels / _column!);
        }
      });
    _seen = CalScope.read(context).day;
    _week = CalScope.read(context).week..first.addListener(_weekMoved);
    _linked = _week.first.value != null;
  }

  /// A Week is shown (its columns tell where they are).
  bool _linked = false;

  /// Over Week's columns, standing on them as they move.
  bool get _onWeek => widget.frame.aligned == 1 && _linked && _week.first.value != null;

  /// Where the strip stands with Week's first column under its first: its days on the columns.
  double _onColumns(double col) => (_week.first.value! - daysBetween(WeekLink.epoch, widget.base)) * col;

  void _weekMoved() {
    // Told while the frame is built (a Week begun): once it is.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _weekMoved();
      });
      return;
    }
    final linked = _week.first.value != null;
    if (linked != _linked) setState(() => _linked = linked);
    if (!_onWeek || _scroll.positions.length != 1) return;
    final target = _onColumns(_morph.column(0));
    if ((target - _scroll.position.pixels).abs() > 0.01) _scroll.jumpTo(target);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final day = CalScope.of(context).day;
    if (sameDay(day, _seen)) return;
    _seen = day;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _show(day);
    });
  }

  @override
  void didUpdateWidget(DayStrip old) {
    super.didUpdateWidget(old);
    // Over Week's columns at last, or off them: the picked day's week onto them, or the day to
    // the middle.
    final a = widget.frame.aligned;
    if (old.frame.aligned != a && (a == 0 || a == 1)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _show(CalScope.read(context).day);
      });
    }
  }

  @override
  void dispose() {
    _week.first.removeListener(_weekMoved);
    _scroll.dispose();
    super.dispose();
  }

  /// [day] to the middle (over Week's columns: onto where they are, their days under its own).
  void _show(DateTime day) {
    if (_scroll.positions.length != 1) return;
    final col = _morph.column(0), pixels = _scroll.position.pixels;
    final target = widget.frame.aligned > 0.5
        ? (_week.first.value != null ? _onColumns(col) : daysBetween(widget.base, mondayOf(day)) * col)
        : (daysBetween(widget.base, day) - FoldCalendar.middle) * col;
    if ((target - pixels).abs() < 0.5) return;
    final over = context.glide;
    if (over == Duration.zero) return _scroll.jumpTo(target);
    // A far week: from the one beside it (nothing between flies past).
    if ((target - pixels).abs() > 14 * col) _scroll.jumpTo(target - (target > pixels ? 7 : -7) * col);
    _scroll.animateTo(target, duration: over, curve: Motion.ease);
  }

  @override
  Widget build(BuildContext context) {
    final m = _morph, col = m.column(0), cell = m.tileRect(0, 0, 0);
    // The columns changed (the strip over Week's): the same days stay in view.
    if (_column != null && _column != col && _scroll.positions.length == 1) {
      _scroll.position.correctPixels(_scroll.position.pixels * col / _column!);
    }
    _column = col;
    final inset = cell.left - widget.frame.left0;
    // Over Week's columns the days go under the hours' corner, which is empty, and a day sliding
    // off the right fades as it goes.
    final edge = widget.frame.gutter * widget.frame.aligned, width = widget.frame.width;
    Widget day(DateTime d) {
      final right = widget.frame.left0 + daysBetween(widget.base, d) * col + inset + cell.width;
      return ListenableBuilder(
        listenable: _scroll,
        builder: (_, tile) {
          final pixels = _scroll.positions.length == 1
              ? _scroll.position.pixels
              : _scroll.initialScrollOffset;
          final shown = edge == 0 ? 1.0 : (1 - (right - pixels - width) / cell.width).clamp(0.0, 1.0);
          return Opacity(opacity: shown * shown, child: tile);
        },
        child: _StripDay(day: d, morph: m, taps: widget.taps, at: cell.shift(Offset(-cell.left + inset, 0))),
      );
    }

    // Its drag moves the columns, which it follows.
    final onWeek = _onWeek;
    final strip = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (box) {
        final e = box.width == 0 ? 0.0 : (edge / box.width).clamp(0.0, 1.0);
        return LinearGradient(
          colors: const [Color(0x00000000), Color(0x00000000), Color(0xff000000)],
          stops: [0, e * 0.98, e],
        ).createShader(box);
      },
      child: CustomScrollView(
        key: const Key('fold-strip'),
        controller: _scroll,
        physics: onWeek ? const NeverScrollableScrollPhysics() : null,
        scrollDirection: Axis.horizontal,
        center: _forward,
        anchor: widget.frame.width == 0 ? 0 : widget.frame.left0 / widget.frame.width,
        slivers: [
          SliverFixedExtentList(
            itemExtent: col,
            delegate: SliverChildBuilderDelegate((_, i) => day(addDays(widget.base, -(i + 1)))),
          ),
          SliverFixedExtentList(
            key: _forward,
            itemExtent: col,
            delegate: SliverChildBuilderDelegate((_, i) => day(addDays(widget.base, i))),
          ),
        ],
      ),
    );
    return WeekDrag(link: _week, enabled: onWeek, child: strip);
  }
}

/// A day of the strip in its column: its tile at [at] and its weekday over it, as [MorphGrid]
/// draws them folded; a tap picks it.
class _StripDay extends StatelessWidget {
  const _StripDay({required this.day, required this.morph, required this.taps, required this.at});

  final DateTime day;
  final FoldMorph morph;
  final OpenTaps taps;
  final Rect at;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), spec = morph.spec;
    final c = day.weekday - 1, phone = taps.phone;
    void pick() {
      state.selectDay(day);
      if (!phone && state.canEdit) taps.onCreating(day);
    }

    // The weekday's place in the tile, as the grid has it folded.
    final label = morph.labelRect(0, 0).shift(Offset(at.left - morph.tileRect(morph.row, 0, 0).left, 0));
    return Stack(
      children: [
        Positioned.fromRect(
          rect: at,
          // Keyed round it: forui's tappable hands its key to the one inside it too.
          child: KeyedSubtree(
            key: Key('strip-day-${day.month}-${day.day}'),
            child: FTappable(
              semanticsLabel: longDay(day),
              onPress: pick,
              builder: (context, variants, _) => DayTile(
                day: day,
                month: DateTime(day.year, day.month),
                t: 0,
                s0: at.size,
                // The month's cell, as the grid has it (a pill's words are laid out for it).
                s1: morph.tileSize(1),
                spec: spec,
                pressed:
                    variants.contains(FTappableVariant.pressed) ||
                    variants.contains(FTappableVariant.hovered),
              ),
            ),
          ),
        ),
        MorphGrid.label(context, spec, label, c, 0, picked: sameDay(day, state.day)),
      ],
    );
  }
}
