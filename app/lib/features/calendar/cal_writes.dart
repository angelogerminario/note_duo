import 'dart:async';

import 'package:flutter/widgets.dart' show Key, VoidCallback;
import 'package:planner/planner.dart';

import '../../design/design.dart' show AppIcons, Notices;
import 'cal_model.dart';
import 'cal_state.dart';
import 'caldav_writes.dart';
import 'device_writes.dart';

/// Deletes [e], one that doesn't repeat; a notice puts it back.
void deleteWithUndo(Notices notices, CalBook state, CalEvent e) {
  final putBack = state.deleteOnce(e);
  if (putBack == null) return;
  notices.undo('Event deleted', icon: AppIcons.delete, key: const Key('event-deleted'), onUndo: putBack);
}

/// What the calendar changes, written to the vault: events to their notes (shown changed at once,
/// until the notes are read again; one write after another), to-dos to To-do.md through its
/// open note (read again at once).
extension CalWrites on CalBook {
  /// What couldn't be saved, for the user.
  static const _event = 'this event';

  /// Saves [e] (new: no id; or changed). [only]: the day of a repeating [e]'s time changed on
  /// its own: the series skips that day and the change is an event of its own naming it, which
  /// takes the series' colour (a colour is the whole series').
  void saveEvent(CalEvent e, {DateTime? only}) {
    if (isDeviceId(e.calendar)) return saveDeviceEvent(e);
    if (isCalDavId(e.calendar)) {
      final was = byId[e.id], at = only == null || !(was?.repeats ?? false) ? null : was!.on(only);
      return saveCalDavEvent(e, was: at?.alone ?? was, occurrence: at?.start);
    }
    if (!canEdit || this.calendarOf(e.calendar).readOnly) return;
    final series = byId[e.id];
    if (only != null && series != null) {
      final single = e.copyWith(id: '', repeat: Repeat.never, until: null, skipped: const {}, color: null);
      showEvents([
        for (final x in events) x.id == series.id ? x.skipping(only) : x,
        single.copyWith(id: '~${series.id}@${isoDay(only)}', series: series.id),
      ]);
      unawaited(queueWrite((w) => w.changeOnce(series, only, single), what: _event, of: series.id));
      return;
    }
    if (series == null) {
      showEvents([...events, e.copyWith(id: '~new${events.length}')]);
      unawaited(queueWrite((w) => w.create(e.copyWith(id: '')), what: _event));
      return;
    }
    showEvents([for (final x in events) x.id == e.id ? e : x]);
    unawaited(queueWrite((w) => w.update(series, e), what: _event, of: series.id));
  }

  /// Deletes [e], one that doesn't repeat, a note of the vault's. What puts it back.
  VoidCallback? deleteOnce(CalEvent e) {
    final own = byId[e.id];
    if (!canEdit || own == null || this.calendarOf(e.calendar).readOnly) return null;
    showEvents([
      for (final x in events)
        if (x.id != e.id) x,
    ]);
    final inTrash = queueWrite((w) => w.delete(own), what: _event, of: own.id);
    return () => unawaited(
      inTrash.then((path) async {
        if (path != null) await queueWrite((w) => w.restore(path), what: _event);
      }),
    );
  }

  /// Deletes [e], or only its time on [only].
  void deleteEvent(CalEvent e, {DateTime? only}) {
    if (isDeviceId(e.calendar)) return deleteDeviceEvent(e);
    if (isCalDavId(e.calendar)) {
      final was = byId[e.id];
      return deleteCalDavEvent(
        e,
        occurrence: only == null || !(was?.repeats ?? false) ? null : was!.on(only)?.start,
      );
    }
    final series = byId[e.id];
    if (!canEdit || series == null || this.calendarOf(e.calendar).readOnly) return;
    if (only != null) {
      showEvents([for (final x in events) x.id == e.id ? x.skipping(only) : x]);
      unawaited(queueWrite((w) => w.skip(series, only), what: _event, of: series.id));
    } else {
      showEvents([
        for (final x in events)
          if (x.id != e.id) x,
      ]);
      unawaited(queueWrite((w) => w.delete(series), what: _event, of: series.id));
    }
  }

  /// The colour of [e]'s series (the event itself when it has none), so every day of it changes.
  void colorSeries(CalEvent e, CalColor? color) {
    final series = byId[e.series ?? e.id] ?? e;
    saveEvent(series.copyWith(color: color?.name));
  }

  // To-dos: written to To-do.md through its open note (it is read again at once).

  void toggleTask(Task t) => todoEdits?.toggle(t.todo);

  /// [t] given the day [d] (dropped on it).
  void moveTask(Task t, DateTime d) => todoEdits?.setDue(t.todo, localDateOf(d));

  /// A new to-do in list [listTitle] (null: the first; a vault without To-do.md gets the note):
  /// the quick entry's (its whole editor is the To-do screen's, internal 1165).
  void addTask(String title, {String? listTitle, DateTime? due, String? place, String? link, String? notes}) {
    final edits = todoEdits;
    if (edits == null) return;
    final list = todoFile?.lists.where((l) => l.title == listTitle).firstOrNull;
    unawaited(
      edits.add(
        title,
        list: list,
        due: due == null ? null : localDateOf(due),
        place: place,
        link: link,
        notes: notes,
      ),
    );
  }
}
