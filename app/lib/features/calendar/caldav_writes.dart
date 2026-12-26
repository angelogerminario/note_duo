import 'dart:async';

import 'package:caldav/caldav.dart' show DavChanged, DavFailure;
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import 'cal_model.dart';
import 'cal_state.dart';
import 'event_menus.dart';

export '../../planner_data/caldav_copy.dart' show isCalDavId;

/// Changes to a CalDAV calendar's events (internal 1131), written to its server: a new event
/// shown at once, a change once the server took it (its calendar read again right after); what
/// the server didn't take in a toast (`DeviceProblems`). A repeating event's time changes alone
/// or with the ones after it (as on the device); its repeat changes from its first time.
extension CalDavWrites on CalBook {
  /// The CalDAV calendars that take new events, named with their account.
  List<Calendar> get calDavTargets => [
    for (final a in calDavAccounts)
      for (final c in a.group.calendars)
        if (!c.readOnly)
          Calendar(
            id: c.id,
            name: '${c.name} · ${a.group.name}',
            color: c.color,
            kind: c.kind,
            writable: true,
          ),
  ];

  /// Saves [e] in its CalDAV calendar: new ([was] null), or [was] changed: as a whole, or a
  /// repeating one's time [occurrence], alone or with the ones after it ([following]).
  void saveCalDavEvent(CalEvent e, {CalEvent? was, DateTime? occurrence, bool following = false}) {
    final sync = calDavSync;
    if (sync == null || this.calendarOf(e.calendar).readOnly) return;
    if (was == null) {
      showEvents([...events, e.copyWith(id: '~new${events.length}')]);
    } else if (occurrence == null) {
      showEvents([for (final x in events) x.id == was.id ? e.copyWith(id: was.id) : x]);
    }
    _write(() => sync.save(e, was: was, occurrence: occurrence, following: following));
  }

  /// Deletes CalDAV event [e]: as a whole, or a repeating one's time [occurrence], alone or with
  /// the ones after it ([following]).
  void deleteCalDavEvent(CalEvent e, {DateTime? occurrence, bool following = false}) {
    final sync = calDavSync;
    if (sync == null || this.calendarOf(e.calendar).readOnly) return;
    if (occurrence == null) {
      showEvents([
        for (final x in events)
          if (x.id != e.id) x,
      ]);
    }
    _write(() => sync.remove(e, occurrence: occurrence, following: following));
  }

  void _write(Future<void> Function() write) => unawaited(
    write().then<void>(
      (_) {},
      onError: (Object error) {
        problem.value = null;
        problem.value = switch (error) {
          DavChanged() => 'This event changed on the server. Showing the latest version.',
          DavFailure(:final message) => message,
          _ => 'Couldn’t save the change.',
        };
      },
    ),
  );
}

/// Saves the editor's [e] (from [o]; null: new) in its CalDAV calendar: a time of a repeating
/// event changed asks whether for this one only or the ones after it too.
void saveToCalDav(
  BuildContext button,
  CalBook state,
  CalEvent e,
  Occurrence? o, {
  required VoidCallback close,
}) {
  final series = o == null ? null : state.byId[o.event.id];
  if (o == null || series == null || !series.repeats) {
    state.saveCalDavEvent(e, was: o?.alone);
    close();
    return;
  }
  void save({required bool following}) {
    state.saveCalDavEvent(e, was: o.alone, occurrence: o.start, following: following);
    close();
  }

  askWhichToSave(button, onOne: () => save(following: false), onFollowing: () => save(following: true));
}

/// Deletes CalDAV event [o] from its details: a repeating one's time asks whether this one
/// only or the ones after it too.
void deleteFromCalDav(BuildContext context, CalBook state, Occurrence o, VoidCallback close) {
  final e = state.byId[o.event.id] ?? o.event;
  void delete({required bool following}) {
    close();
    state.deleteCalDavEvent(e, occurrence: o.start, following: following);
  }

  if (!e.repeats) {
    close();
    return state.deleteCalDavEvent(e);
  }
  askWhichToDelete(
    context,
    onOne: () => delete(following: false),
    onFollowing: () => delete(following: true),
  );
}
