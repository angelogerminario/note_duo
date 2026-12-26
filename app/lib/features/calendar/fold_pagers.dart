import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'fold_geometry.dart';
import 'fold_grid.dart';
import 'open_tile.dart';

/// Pages a step apart (months) from a fixed first one, following a value: the next or
/// last one slides in; a far one comes in beside the page shown (that page standing in for it,
/// then swapped for its own: nothing between flies past). A page's value never changes while it
/// shows (a swipe can't jump). Hidden (under the open month), it jumps.
mixin FollowPages<W extends StatefulWidget> on State<W> {
  static const _base = 100000;

  late final PageController pages;
  late final DateTime _origin;
  ({int page, DateTime value})? _bridge;

  /// Moving on its own (its page turns aren't the user's).
  bool moving = false;

  DateTime step(DateTime from, int n);
  int stepsBetween(DateTime a, DateTime b);

  void startAt(DateTime value) {
    _origin = value;
    pages = PageController(initialPage: _base);
  }

  DateTime valueAt(int page) {
    if (_bridge case (page: final p, value: final v) when p == page) return v;
    return step(_origin, page - _base);
  }

  int get shownPage => pages.hasClients ? (pages.page ?? _base.toDouble()).round() : _base;

  /// Shows [value]'s page.
  void follow(DateTime value) {
    final page = shownPage;
    if (valueAt(page) == value) return;
    final to = _base + stepsBetween(_origin, value);
    final over = context.glide;
    if (over == Duration.zero || !TickerMode.valuesOf(context).enabled || !pages.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pages.hasClients) pages.jumpToPage(to);
      });
      return;
    }
    final side = to > page ? 1 : -1;
    final far = (to - page).abs() > 1;
    if (far) _bridge = (page: page + side, value: value);
    moving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !pages.hasClients) return;
      pages.animateToPage(page + side, duration: over, curve: Motion.ease).whenComplete(() {
        if (!mounted) return;
        if (far && pages.hasClients) {
          pages.jumpToPage(to);
          setState(() => _bridge = null);
        }
        moving = false;
      });
    });
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }
}

/// The open month: a page a month under the weekdays (they stay still), its days with their
/// events ([MorphGrid] open, [taps]). A swipe turns the month shown (nothing is picked); a day
/// picked elsewhere, Today or ‹ › bring theirs.
class MonthPager extends StatefulWidget {
  const MonthPager({super.key, required this.frame, required this.taps});

  final FoldFrame frame;
  final OpenTaps taps;

  @override
  State<MonthPager> createState() => _MonthPagerState();
}

class _MonthPagerState extends State<MonthPager> with FollowPages<MonthPager> {
  @override
  DateTime step(DateTime from, int n) => DateTime(from.year, from.month + n);
  @override
  int stepsBetween(DateTime a, DateTime b) => monthsBetween(a, b);

  late final CalState _state;

  @override
  void initState() {
    super.initState();
    _state = CalScope.read(context);
    startAt(_state.month);
    _state.shownMonth.addListener(_shown);
  }

  @override
  void dispose() {
    _state.shownMonth.removeListener(_shown);
    super.dispose();
  }

  void _shown() => follow(_state.month);

  /// A month swiped to past half shows (its title), nothing picked.
  void _turned(int page) {
    if (!moving) CalScope.read(context).showMonth(valueAt(page));
  }

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context);
    return PageView.builder(
      key: const Key('fold-month'),
      controller: pages,
      onPageChanged: _turned,
      itemBuilder: (context, page) {
        final month = valueAt(page);
        final picked = state.day.year == month.year && state.day.month == month.month;
        return MorphGrid(
          key: ValueKey(month),
          month: month,
          frame: widget.frame,
          row: picked ? weekRowOf(month, state.day) : 0,
          t: 1,
          labels: false,
          taps: widget.taps,
        );
      },
    );
  }
}
