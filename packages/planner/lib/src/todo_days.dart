import 'package:obsidian_md/obsidian_md.dart' show LocalDate;

import 'days.dart';
import 'todo_file.dart';

// The to-dos by day: Upcoming's groups (the To-do screen) and the calendar's (its days and its
// to-do list). A to-do with a day that isn't done by then comes along to today (internal 891):
// it shows there, its day in red, until it is ticked; its day isn't rewritten.

/// A heading and its to-dos: a day's, the late ones', the undated ones'.
typedef TodoGroup = ({String title, bool late, List<Todo> items});

/// Upcoming: every list's open to-dos together, by day: the late ones, then each day from
/// [today], then those without a day (in the file's order within each).
List<TodoGroup> upcomingGroups(Iterable<Todo> todos, DateTime today) {
  final day0 = localDateOf(today);
  final open = [
    for (final t in todos)
      if (!t.done) t,
  ];
  // Sorted by day, the file's order kept within a day.
  final dated = [
    for (final (i, t) in open.indexed)
      if (t.due != null) (i, t),
  ]..sort((a, b) => a.$2.due!.compareTo(b.$2.due!) != 0 ? a.$2.due!.compareTo(b.$2.due!) : a.$1 - b.$1);
  final late = [
    for (final (_, t) in dated)
      if (t.due!.compareTo(day0) < 0) t,
  ];
  final groups = <TodoGroup>[if (late.isNotEmpty) (title: 'Late', late: true, items: late)];
  LocalDate? day;
  for (final (_, t) in dated) {
    if (t.due!.compareTo(day0) < 0) continue;
    if (t.due != day) {
      day = t.due;
      groups.add((title: dayTitle(dateOf(t.due!), dayOnly(today)), late: false, items: []));
    }
    groups.last.items.add(t);
  }
  final undated = [
    for (final t in open)
      if (t.due == null) t,
  ];
  if (undated.isNotEmpty) groups.add((title: 'No Date', late: false, items: undated));
  return groups;
}

/// The to-dos a day of the calendar shows: [today], the open ones due then or before (the late
/// ones first) and those ticked that day; a day to come, its open ones; a day gone, those
/// ticked on it.
List<Todo> todosOn(Iterable<Todo> todos, DateTime day, DateTime today) {
  final d = localDateOf(day), now = localDateOf(today);
  final isToday = d == now;
  final out = <Todo>[];
  for (final t in todos) {
    if (t.done) {
      if (t.doneOn == d) out.add(t);
    } else if (t.due case final due?) {
      if (isToday ? due.compareTo(d) <= 0 : (due == d && d.compareTo(now) > 0)) out.add(t);
    }
  }
  return out..sort((a, b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    final ad = a.due, bd = b.due;
    if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
    return a.title.compareTo(b.title);
  });
}

/// The calendar's to-do list: the open ones by when (Expired, Today, Tomorrow, This Week,
/// Later, Someday), then those done in the last 30 days (the latest first).
List<TodoGroup> todoGroups(Iterable<Todo> todos, DateTime today) {
  final day0 = dayOnly(today);
  final late = <Todo>[], now = <Todo>[], next = <Todo>[], week = <Todo>[], later = <Todo>[];
  final someday = <Todo>[], done = <Todo>[];
  final sunday = addDays(mondayOf(day0), 6);
  for (final t in todos) {
    if (t.done) {
      if (t.doneOn == null || daysBetween(dateOf(t.doneOn!), day0) <= 30) done.add(t);
      continue;
    }
    final due = t.due == null ? null : dateOf(t.due!);
    if (due == null) {
      someday.add(t);
    } else if (due.isBefore(day0)) {
      late.add(t);
    } else if (sameDay(due, day0)) {
      now.add(t);
    } else if (sameDay(due, addDays(day0, 1))) {
      next.add(t);
    } else if (!due.isAfter(sunday)) {
      week.add(t);
    } else {
      later.add(t);
    }
  }
  const never = LocalDate(9999, 12, 31);
  int byDue(Todo a, Todo b) => (a.due ?? never).compareTo(b.due ?? never) != 0
      ? (a.due ?? never).compareTo(b.due ?? never)
      : a.title.compareTo(b.title);
  done.sort((a, b) => (b.doneOn ?? never).compareTo(a.doneOn ?? never));
  return [
    (title: 'Expired', late: true, items: late..sort(byDue)),
    (title: 'Today', late: false, items: now..sort(byDue)),
    (title: 'Tomorrow', late: false, items: next..sort(byDue)),
    (title: 'This Week', late: false, items: week..sort(byDue)),
    (title: 'Later', late: false, items: later..sort(byDue)),
    (title: 'Someday', late: false, items: someday..sort(byDue)),
    (title: 'Done', late: false, items: done),
  ].where((g) => g.items.isNotEmpty).toList();
}
