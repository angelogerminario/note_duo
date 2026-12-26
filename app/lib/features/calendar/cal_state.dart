import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import 'cal_book.dart';
import 'cal_types.dart';
import 'week_link.dart';

export 'cal_book.dart';
export 'cal_types.dart';
export 'cal_writes.dart';

/// The calendar screen's state, shared by its page and its part of the sidebar: what the calendar
/// holds ([CalBook]) and the view's own (the day picked, the view, the fold, Week's columns, the
/// detail shown; internal 894).
class CalState extends CalBook {
  CalState(super.data, {String? views, super.onSaveFailed}) {
    day = today;
    shownMonth.value = DateTime(today.year, today.month);
    _readViews(views);
  }

  /// The day picked.
  late DateTime day;

  /// The month Month shows (its first day): the picked day's, or one swiped to (a swipe
  /// picks nothing). Its own notifier: a swipe turns only it, so only what shows it (the title,
  /// Today, the month's pages) hears it.
  final shownMonth = ValueNotifier<DateTime>(DateTime(2000));
  DateTime get month => shownMonth.value;
  set month(DateTime m) => shownMonth.value = DateTime(m.year, m.month);

  /// The view under the calendar on top, a phone's and with room's (never Month: Month is the
  /// calendar unfolded, [Fold.full]).
  CalView under = CalView.schedule, wideUnder = CalView.week;

  /// Where the calendar on top rests (on its strip: a phone opens on Schedule, with room on Week).
  Fold fold = Fold.strip, wideFold = Fold.strip;

  /// The view shown: Month when the calendar is unfolded, else the one under it.
  CalView get view => fold == Fold.full ? CalView.month : under;
  CalView get wideView => wideFold == Fold.full ? CalView.month : wideUnder;
  Fold foldOf({required bool wide}) => wide ? wideFold : fold;

  /// Week's columns, scrolling on their own (the strip over them follows).
  final week = WeekLink();

  /// The month shown or Week's first day changed: what names them (the title, Today) hears it.
  late final Listenable shownDays = Listenable.merge([shownMonth, week.firstDay]);

  /// The event or to-do whose details show beside it (with room), by its key.
  final detail = ValueNotifier<String?>(null);

  @override
  void take(CalData data) {
    if (!sameDay(data.today, today) && sameDay(day, today)) {
      day = data.today;
      month = DateTime(day.year, day.month);
    }
    super.take(data);
  }

  // The views kept on the device: "<phone's>|<with room's>", Month for the calendar unfolded.

  void _readViews(String? views) {
    final parts = (views ?? '').split('|');
    CalView? named(int i) => i < parts.length ? CalView.values.asNameMap()[parts[i]] : null;
    if (named(0) case final v?) {
      fold = v == CalView.month ? Fold.full : Fold.strip;
      if (v != CalView.month) under = v.within(CalView.phone);
    }
    if (named(1) case final v?) {
      wideFold = v == CalView.month ? Fold.full : Fold.strip;
      if (v != CalView.month) wideUnder = v.within(CalView.wide);
    }
  }

  void _keepViews() =>
      unawaited(settings?.setCalendarView('${view.name}|${wideView.name}') ?? Future.value());

  void selectDay(DateTime d) => _set(() {
    day = dayOnly(d);
    month = DateTime(d.year, d.month);
  });

  void showMonth(DateTime m) {
    month = m;
  }

  /// Month unfolds the calendar; another view goes under it, the calendar folding to its strip.
  void showView(CalView v, {required bool wide}) {
    _set(() {
      final f = v == CalView.month ? Fold.full : Fold.strip;
      if (wide) {
        wideFold = f;
        if (v != CalView.month) wideUnder = v;
      } else {
        fold = f;
        if (v != CalView.month) under = v;
      }
    });
    _keepViews();
  }

  void setFold(Fold f, {required bool wide}) {
    _set(() => wide ? wideFold = f : fold = f);
    _keepViews();
  }

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    detail.dispose();
    shownMonth.dispose();
    week.dispose();
    super.dispose();
  }
}

/// The calendar's state for what is under it.
class CalScope extends StatelessWidget {
  const CalScope({super.key, required this.state, required this.child});

  final CalState state;
  final Widget child;

  /// The state, listening to all of it: the data and the view.
  static CalState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AllScope>()!.notifier!;

  /// What the calendar holds, listening to that only: a day picked or the view changed rebuilds nothing.
  static CalBook book(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_BookScope>()!.book;

  /// Without listening (for callbacks).
  static CalState read(BuildContext context) => context.getInheritedWidgetOfExactType<_AllScope>()!.notifier!;

  @override
  Widget build(BuildContext context) => _AllScope(
    notifier: state,
    child: _BookScope(book: state, notifier: state.dataChanges, child: child),
  );
}

class _AllScope extends InheritedNotifier<CalState> {
  const _AllScope({required super.notifier, required super.child});
}

class _BookScope extends InheritedNotifier<Listenable> {
  const _BookScope({required this.book, required super.notifier, required super.child});

  final CalBook book;
}
