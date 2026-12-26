import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'caldav_writes.dart';
import 'device_writes.dart';
import 'event_menus.dart';

// What the event editor does with an event: its day and hours, saving it, letting it go.

/// Saves [e] as edited ([o]: the event and time it was; null: a new one): a repeating event's
/// change asks at [button] whether it is for this time only or all (its [color] is always all of
/// them). Each note is written once, its colour with the rest. [close] once it is saved.
void saveEdited(
  BuildContext button,
  CalBook state,
  CalEvent e,
  Occurrence? o, {
  required CalColor? color,
  required VoidCallback close,
}) {
  if (isDeviceId(e.calendar)) {
    return saveToDevice(button, state, e, changed: o == null || changedBeyondColor(e, o), close: close);
  }
  if (isCalDavId(e.calendar)) {
    if (o != null && !changedBeyondColor(e, o)) return close();
    return saveToCalDav(button, state, e, o, close: close);
  }
  final own = o == null ? null : state.byId[o.event.id];
  if (own == null || !own.repeats) {
    // New, on its own, or one time of a series changed on its own (its colour the series').
    final series = own?.series == null ? null : state.byId[own!.series];
    if (series == null) {
      state.saveEvent(e.copyWith(color: color?.name));
    } else {
      state.saveEvent(e);
      if (color?.name != series.color) state.colorSeries(series, color);
    }
    return close();
  }
  if (!changedBeyondColor(e, o!)) {
    if (color?.name != own.color) state.colorSeries(own, color);
    return close();
  }
  askWhichToSave(
    button,
    onOne: () {
      state.saveEvent(e, only: o.day);
      if (color?.name != own.color) state.colorSeries(own, color);
      close();
    },
    title: own.title,
    onAll: () {
      // The series keeps its first day; its time of day and length are the new ones.
      final day = own.start;
      final first = DateTime(day.year, day.month, day.day, e.start.hour, e.start.minute);
      state.saveEvent(
        e.copyWith(
          id: own.id,
          start: first,
          end: first.add(e.length),
          skipped: own.skipped,
          color: color?.name,
        ),
      );
      close();
    },
  );
}

/// Whether [e] differs from [o] in more than its colour.
bool changedBeyondColor(CalEvent e, Occurrence o) {
  final was = o.alone;
  return e.title != was.title ||
      e.start != was.start ||
      e.end != was.end ||
      e.allDay != was.allDay ||
      e.calendar != was.calendar ||
      e.location != was.location ||
      e.link != was.link ||
      e.notes != was.notes ||
      e.reminder != was.reminder ||
      e.urgency != was.urgency ||
      e.repeat != was.repeat ||
      e.until != was.until;
}

/// [e] beginning on [day], at its hours and as long as it was.
CalEvent onDay(CalEvent e, DateTime day) {
  final start = DateTime(day.year, day.month, day.day, e.start.hour, e.start.minute);
  return e.copyWith(start: start, end: start.add(e.end.difference(e.start)));
}

/// [e] from [start], as long as it was, or to [end] (one before it begins: the next day's).
CalEvent withHours(CalEvent e, {FTime? start, FTime? end}) {
  final d = e.start;
  if (start != null) {
    final from = DateTime(d.year, d.month, d.day, start.hour, start.minute);
    return e.copyWith(start: from, end: from.add(e.length));
  }
  if (end == null) return e;
  var to = DateTime(d.year, d.month, d.day, end.hour, end.minute);
  if (!to.isAfter(e.start)) to = to.add(const Duration(days: 1));
  return e.copyWith(end: to);
}

