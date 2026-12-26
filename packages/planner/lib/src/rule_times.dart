// The package's own steps, taken one at a time: its public way in goes on to the year 9999 for a
// rule no day fits, and never comes back from some hourly ones.
// ignore_for_file: implementation_imports
import 'package:rrule/rrule.dart';
import 'package:rrule/src/iteration/date_set.dart';
import 'package:rrule/src/iteration/date_set_filtering.dart';
import 'package:rrule/src/iteration/frequency_interval.dart';
import 'package:rrule/src/iteration/set_positions_list.dart';

/// A rule read from a note or a calendar, or null when it can't be followed.
RecurrenceRule? readRecurrence(String rule) {
  try {
    final r = RecurrenceRule.fromString('RRULE:$rule');
    return r.actualInterval < 1 || (r.count ?? 1) < 1 ? null : r;
  } on Object {
    return null;
  }
}

/// After so many looks in a row without a time, a rule has no more (some eight years of days).
const _emptyAtMost = 3000;

/// All the looks at a rule, whatever it says.
const _looksAtMost = 100000;

/// The times of [rule] from [start] (UTC, standing for the wall clock), in order. It always ends:
/// a rule may ask for a day that never comes (30 February).
Iterable<DateTime> ruleTimes(RecurrenceRule rule, DateTime start) sync* {
  final looks = rule.frequency > Frequency.daily ? _often(rule, start) : _byPeriod(rule, start);
  var empty = 0, all = 0, left = rule.count;
  for (final t in looks) {
    if (++all > _looksAtMost) return;
    if (t == null || t.isBefore(start)) {
      if (++empty > _emptyAtMost) return;
      continue;
    }
    if (t.year > 2200 || (rule.until != null && t.isAfter(rule.until!))) return;
    empty = 0;
    yield t;
    if (left != null && --left <= 0) return;
  }
}

/// [ruleTimes] for a rule of which only the days count: an hourly one that falls on every day gives
/// one time a day, and so does one with too many times a day.
Iterable<DateTime> ruleDays(RecurrenceRule rule, DateTime start) {
  if (rule.count != null || rule.hasBySetPositions) return ruleTimes(rule, start);
  final often = rule.frequency > Frequency.daily, until = rule.until;
  int size(List<int> list) => list.isEmpty ? 1 : list.length;
  final timed = rule.hasByHours || rule.hasByMinutes || rule.hasBySeconds;
  final onceADay = often
      ? !timed && rule.actualInterval * _secondsOf(rule.frequency) <= _day
      : size(rule.byHours) * size(rule.byMinutes) * size(rule.bySeconds) > 100;
  if (!onceADay) return ruleTimes(rule, start);
  return ruleTimes(
    RecurrenceRule(
      frequency: often ? Frequency.daily : rule.frequency,
      interval: often ? 1 : rule.interval,
      until: until == null ? null : DateTime.utc(until.year, until.month, until.day, 23, 59, 59),
      byWeekDays: rule.byWeekDays,
      byMonthDays: rule.byMonthDays,
      byYearDays: rule.byYearDays,
      byWeeks: rule.byWeeks,
      byMonths: rule.byMonths,
      weekStart: rule.weekStart,
    ),
    start,
  );
}

const _day = 86400;

int _secondsOf(Frequency f) => switch (f) {
  Frequency.secondly => 1,
  Frequency.minutely => 60,
  Frequency.hourly => 3600,
  _ => _day,
};

/// The times of a daily to yearly rule; null for a day, a month… without one.
Iterable<DateTime?> _byPeriod(RecurrenceRule rule, DateTime start) sync* {
  final noDays =
      rule.byWeekDays.isEmpty && rule.byMonthDays.isEmpty && rule.byYearDays.isEmpty && rule.byWeeks.isEmpty;
  final f = rule.frequency;
  final full = rule.copyWith(
    byWeekDays: noDays && f == Frequency.weekly ? [ByWeekDayEntry(start.weekday)] : null,
    byMonthDays: noDays && (f == Frequency.monthly || f == Frequency.yearly) ? [start.day] : null,
    byMonths: noDays && f == Frequency.yearly && rule.byMonths.isEmpty ? [start.month] : null,
  );
  final times = [
    for (final h in rule.hasByHours ? rule.byHours : [start.hour])
      for (final m in rule.hasByMinutes ? rule.byMinutes : [start.minute])
        for (final s in rule.hasBySeconds ? rule.bySeconds : [start.second])
          Duration(hours: h, minutes: m, seconds: s),
  ];
  var at = start;
  while (at.year <= 2200) {
    final dates = makeDateSet(full, DateTime.utc(at.year, at.month, at.day));
    final filtered = removeFilteredDates(full, dates);
    var any = false;
    if (full.hasBySetPositions) {
      for (final t in buildSetPositionsList(full, dates, times)) {
        any = true;
        yield t;
      }
    } else {
      for (final date in dates.includedDates) {
        for (final time in times) {
          any = true;
          yield date.add(time);
        }
      }
    }
    if (!any) yield null;
    at = addFrequencyAndInterval(full, at, wereDatesFiltered: filtered);
  }
}

/// The times of an hourly to secondly rule; null for one its days or hours leave out, the rest of
/// that day, hour or minute passed over.
Iterable<DateTime?> _often(RecurrenceRule rule, DateTime start) sync* {
  final step = rule.actualInterval * _secondsOf(rule.frequency);
  final from = start.millisecondsSinceEpoch ~/ 1000;
  final byDay = rule.copyWith(frequency: Frequency.daily);
  var t = from, day = -1, fits = false;
  // The first time at or after the next [unit]'s start.
  int next(int unit) => from + (((t ~/ unit + 1) * unit - from + step - 1) ~/ step) * step;
  while (true) {
    final at = DateTime.fromMillisecondsSinceEpoch(t * 1000, isUtc: true);
    if (at.year > 2200) return;
    if (t ~/ _day != day) {
      day = t ~/ _day;
      final dates = makeDateSet(byDay, DateTime.utc(at.year, at.month, at.day));
      removeFilteredDates(byDay, dates);
      fits = dates.includedDates.isNotEmpty;
    }
    final skip = !fits
        ? _day
        : rule.hasByHours && !rule.byHours.contains(at.hour)
        ? 3600
        : rule.hasByMinutes && !rule.byMinutes.contains(at.minute)
        ? 60
        : 0;
    if (skip > 0) {
      yield null;
      t = next(skip);
      continue;
    }
    yield rule.hasBySeconds && !rule.bySeconds.contains(at.second) ? null : at;
    t += step;
  }
}
