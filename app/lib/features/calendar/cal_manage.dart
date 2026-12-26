import 'dart:async';

import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_state.dart';

/// What the sidebar's sections change (internal 1006): what shows on this device, the vault's
/// calendars (their folders in `Events/`), To-do.md's lists, the countries whose holidays show.
/// A calendar or list hidden keeps hidden through a rename.
extension CalManage on CalBook {
  // Showing and hiding.

  void toggleCalendar(String id) =>
      setHidden(hidden.contains(id) ? ({...hidden}..remove(id)) : {...hidden, id});

  /// Shows all of [g]'s calendars if any is hidden, else hides them all.
  void toggleGroup(CalGroup g) {
    final ids = g.calendars.map((c) => c.id).toSet();
    setHidden(ids.any(hidden.contains) ? hidden.difference(ids) : {...hidden, ...ids});
  }

  /// [from]'s hidden state, and how it notifies, carried over to [to] (a calendar renamed; null:
  /// gone).
  void _rehide(String from, String? to) {
    unawaited(settings?.renameCalendarAlerts(from, to));
    if (!hidden.contains(from)) return;
    setHidden(
      {...hidden}
        ..remove(from)
        ..addAll([?to]),
    );
  }

  // The vault's calendars.

  /// A calendar's colour: a vault calendar's folder look, a country's holidays' kept on this
  /// device, a subscription's in the vault's list. A to-do list has none of its own.
  void setCalendarColor(String id, CalColor color) {
    final c = calendars[id];
    if (c == null || c.isTasks) return;
    showCalendar(Calendar(id: id, name: c.name, color: color.name, kind: c.kind));
    if (c.kind == CalendarKind.subscription) {
      if (feedOf(id) case final f?) unawaited(subscriptionEdits?.recolor(f.sub.id, color.name));
    } else if (c.kind == CalendarKind.holidays) {
      _setPicks([
        for (final (i, p) in holidayPicks.indexed)
          _colored(p, holidayCalendarId(p) == id ? color.name : _colorAt(i, p)),
      ]);
    } else {
      unawaited(queueWrite((w) => w.setCalendarColor(id, color.name), what: 'this calendar', of: id));
    }
  }

  /// A new calendar named [name] (its folder in `Events/`); its id, null when it can't be made.
  Future<String?> createCalendar(String name) =>
      queueWrite((w) => w.createCalendar(name), what: 'this calendar');

  /// Calendar [id] renamed [name] (its folder; its events' links follow); its new id, null when
  /// it can't be.
  Future<String?> renameCalendar(String id, String name) async {
    final to = await queueWrite((w) => w.renameCalendar(id, name));
    if (to != null) _rehide(id, to);
    return to;
  }

  /// The event notes in calendar [id]'s folder (a series is one).
  int eventCount(String id) => events.where((e) => e.calendar == id).length;

  /// Calendar [id]'s folder to the vault's trash with its events, as Files deletes a folder.
  Future<void> deleteCalendar(String id) async {
    showEvents([
      for (final e in events)
        if (e.calendar != id) e,
    ]);
    final gone = await queueWrite(
      (w) async {
        await w.deleteCalendar(id);
        return true;
      },
      what: 'this calendar',
      of: id,
    );
    if (gone != null) _rehide(id, null);
  }

  // To-do.md's lists.

  /// The list of calendar [id] ([taskListId]) as To-do.md has it now.
  TodoList? listOf(String id) => todoFile?.lists.where((l) => l.title == taskListTitle(id)).firstOrNull;

  Future<void> addList(String title) async => await todoEdits?.addList(title);

  void renameList(String id, String title) {
    final list = listOf(id), edits = todoEdits;
    if (list == null || edits == null || title.trim().isEmpty) return;
    edits.renameList(list, title);
    _rehide(id, taskListId(title.trim()));
  }

  void deleteList(String id) {
    final list = listOf(id), edits = todoEdits;
    if (list == null || edits == null) return;
    edits.deleteList(list);
    _rehide(id, null);
  }

  // The holidays' countries, kept on this device.

  /// [country]'s holidays added (in [region]), in a colour none of the others has.
  void addHolidays(String country, {String? region}) {
    final now = [for (final (i, p) in holidayPicks.indexed) _colored(p, _colorAt(i, p))];
    final id = holidayCalendarId((country: country, region: region, color: null));
    if (now.any((p) => holidayCalendarId(p) == id)) return;
    final taken = {for (final p in now) p.color};
    final color = holidayColors.firstWhere(
      (c) => !taken.contains(c),
      orElse: () => holidayColorAt(now.length),
    );
    _setPicks([...now, (country: country, region: region, color: color)]);
  }

  /// The holidays of calendar [id] made [region]'s (null: the national ones).
  void setHolidayRegion(String id, String? region) {
    final picked = holidayPicks.where((p) => holidayCalendarId(p) == id).firstOrNull;
    if (picked == null) return;
    _setPicks([
      for (final (i, p) in holidayPicks.indexed)
        _colored(p == picked ? (country: p.country, region: region, color: null) : p, _colorAt(i, p)),
    ]);
    _rehide(id, holidayCalendarId((country: picked.country, region: region, color: null)));
  }

  /// Calendar [id]'s holidays shown no more.
  void removeHolidays(String id) {
    _setPicks([
      for (final (i, p) in holidayPicks.indexed)
        if (holidayCalendarId(p) != id) _colored(p, _colorAt(i, p)),
    ]);
    _rehide(id, null);
  }

  /// A pick's colour as it shows: its own, else its place's (written down with the first change,
  /// so the others keep theirs as one goes).
  String _colorAt(int i, HolidayPick p) =>
      p.color ?? calendars[holidayCalendarId(p)]?.color ?? holidayColorAt(i);

  HolidayPick _colored(HolidayPick p, String color) => (country: p.country, region: p.region, color: color);

  void _setPicks(List<HolidayPick> picks) {
    if (settings case final s?) unawaited(s.setHolidays(picks));
  }
}
