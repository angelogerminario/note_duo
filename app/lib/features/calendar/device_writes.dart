import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'caldav_writes.dart';
import 'event_menus.dart';

export '../../planner_data/device_events.dart' show isDeviceId;

/// Changes to the device's calendars' events (internal 1113), saved through the system's
/// calendars (EventKit): shown changed at once, then read again from the device (a change it
/// didn't take goes back, its reason in a toast, [DeviceProblems]). Each time of a repeating
/// event is an event of its own here; a change to one is to it alone or to it and the ones
/// after it (EventKit's two spans, Apple Calendar's words).
extension DeviceWrites on CalBook {
  /// Whether [e] can be changed here: a device or CalDAV event in a calendar its account lets
  /// change, a vault event in a vault that can be written.
  bool canChange(CalEvent e) {
    final c = this.calendarOf(e.calendar);
    return switch (c.kind) {
      CalendarKind.device => !c.readOnly && device.$2 != null,
      CalendarKind.caldav => !c.readOnly && calDavSync != null,
      _ => canEdit && !c.readOnly,
    };
  }

  /// The calendars [editing] can go in: a new event's, the vault's then the device's and the
  /// CalDAV accounts' that take changes (named with their account); an event's, those of its
  /// own kind (vault or device), a CalDAV event's its own (internal 1131).
  List<Calendar> calendarsFor(CalEvent? editing) {
    final onDevice = [
      for (final a in accounts)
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
    if (editing == null || editing.id.isEmpty) return [...eventCalendars, ...onDevice, ...calDavTargets];
    if (isCalDavId(editing.calendar)) {
      return [
        for (final c in calDavTargets)
          if (c.id == editing.calendar) c,
      ];
    }
    return isDeviceId(editing.calendar) ? onDevice : eventCalendars;
  }

  /// Saves [e] in its device calendar: new, or a time changed alone or with the ones after it
  /// ([following]). A new event can repeat; an event's repeat is the Calendar app's to change.
  void saveDeviceEvent(CalEvent e, {bool following = false}) {
    final target = this.calendarOf(e.calendar);
    if (target.kind != CalendarKind.device || target.readOnly) return;
    final time = deviceTime(e.id), was = byId[e.id];
    showEvents(
      time == null
          ? [...events, e.copyWith(id: '~new${events.length}')]
          : [for (final x in events) x.id == e.id ? e : x],
    );
    DateTime last(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59, 59);
    _write(
      (d) => d.save((
        calendar: deviceRawId(e.calendar),
        id: time?.id,
        occurrence: time?.occurrence,
        following: following,
        title: e.title,
        start: e.start,
        end: e.allDay ? last(e.end) : e.end,
        allDay: e.allDay,
        location: e.location,
        notes: e.notes,
        url: e.link,
        changeReminder: (was?.reminder) != e.reminder,
        reminder: e.reminder,
        repeat: time?.repeat == null && e.repeats ? e.repeat.name : null,
        until: e.until == null ? null : last(e.until!),
      )),
    );
  }

  /// Deletes [e]'s time, or it and the ones after it ([following]).
  void deleteDeviceEvent(CalEvent e, {bool following = false}) {
    final time = deviceTime(e.id);
    if (time == null || !canChange(e)) return;
    bool goes(CalEvent x) {
      if (x.id == e.id) return true;
      final t = deviceTime(x.id);
      return following && t != null && t.id == time.id && !t.occurrence.isBefore(time.occurrence);
    }

    showEvents([
      for (final x in events)
        if (!goes(x)) x,
    ]);
    _write((d) => d.remove(time.id, time.occurrence, following: following));
  }

  void _write(Future<void> Function(DeviceEvents device) write) {
    final (_, device) = this.device;
    if (device == null) return;
    unawaited(
      write(device).then<void>(
        (_) {},
        onError: (Object error) {
          problem.value = null;
          problem.value = error is DeviceCalendarFailure ? error.message : 'Couldn’t save the change.';
        },
      ),
    );
  }
}

/// A repeating device event's repeat in words; null for one that doesn't.
String? deviceRepeatLabel(CalBook state, CalEvent e) {
  final t = state.deviceTime(e.id);
  if (t?.repeat == null) return null;
  final repeat = Repeat.values.asNameMap()[t!.repeat];
  final words = repeat == null || repeat == Repeat.custom ? 'Repeats' : repeat.label(t.start);
  return t.until == null ? words : '$words, until ${shortDay(t.until!)}';
}

/// Saves the editor's [e] in a device calendar: a repeating event's time [changed] asks whether
/// for this one only or the ones after it too.
void saveToDevice(
  BuildContext button,
  CalBook state,
  CalEvent e, {
  required bool changed,
  required VoidCallback close,
}) {
  if (!changed || state.deviceTime(e.id)?.repeat == null) {
    if (changed || state.deviceTime(e.id) == null) state.saveDeviceEvent(e);
    close();
    return;
  }
  void save({required bool following}) {
    state.saveDeviceEvent(e, following: following);
    close();
  }

  askWhichToSave(button, onOne: () => save(following: false), onFollowing: () => save(following: true));
}

/// Deletes device event [e] from its details: a repeating one's asks whether this time only or
/// the ones after it too.
void deleteFromDevice(BuildContext context, CalBook state, CalEvent e, VoidCallback close) {
  void delete({required bool following}) {
    close();
    state.deleteDeviceEvent(e, following: following);
  }

  if (state.deviceTime(e.id)?.repeat == null) return delete(following: false);
  askWhichToDelete(
    context,
    onOne: () => delete(following: false),
    onFollowing: () => delete(following: true),
  );
}

/// [child] with a toast each time a change to the device's calendars wasn't taken.
class DeviceProblems extends StatefulWidget {
  const DeviceProblems({super.key, required this.state, required this.child});

  final CalBook state;
  final Widget child;

  @override
  State<DeviceProblems> createState() => _DeviceProblemsState();
}

class _DeviceProblemsState extends State<DeviceProblems> {
  @override
  void initState() {
    super.initState();
    widget.state.problem.addListener(_show);
  }

  @override
  void didUpdateWidget(DeviceProblems old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      old.state.problem.removeListener(_show);
      widget.state.problem.addListener(_show);
    }
  }

  @override
  void dispose() {
    widget.state.problem.removeListener(_show);
    super.dispose();
  }

  void _show() {
    final message = widget.state.problem.value;
    if (message == null || !mounted) return;
    showFToast(
      context: context,
      icon: const Icon(FLucideIcons.calendarX),
      title: const Text('Not saved'),
      description: Text(message, key: const Key('device-problem')),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
