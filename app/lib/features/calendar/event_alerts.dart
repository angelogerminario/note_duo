import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'editor_parts.dart';

// How the calendars' events notify (internal 1289, 1291): a calendar's own level, kept on this
// device, and an event's reminder and urgency in its editor.

extension CalAlerts on CalBook {
  /// How calendar [id] notifies as picked on this device; null: as its kind does.
  Urgency? alertLevel(String id) => alerts.levels[id];

  void setAlertLevel(String id, Urgency? level) =>
      unawaited(settings?.setCalendarAlerts(id, level) ?? Future.value());

  /// [e] with a time or all day, with the reminder one begins with (all day: on the day).
  CalEvent withAllDay(CalEvent e, {required bool allDay}) {
    final d = dayOnly(e.start);
    return allDay
        ? e.copyWith(allDay: true, start: d, end: dayOnly(e.end), reminder: null)
        : e.copyWith(
            allDay: false,
            start: d.add(const Duration(hours: 10)),
            end: d.add(const Duration(hours: 11)),
            reminder: alerts.reminder,
          );
  }
}

/// Calendar [c]'s Notifications: as its kind's do, or a level picked for this device.
MenuSubmenu alertsMenu(CalBook state, Calendar c) {
  final level = state.alertLevel(c.id);
  MenuAction pick(String title, String detail, Urgency? value) => MenuAction(
    key: Key('alerts-${value?.name ?? 'usual'}'),
    title: title,
    subtitle: detail,
    checked: level == value,
    onPress: () => state.setAlertLevel(c.id, value),
  );
  return MenuSubmenu(
    key: const Key('calendar-alerts'),
    title: 'Notifications',
    icon: level == Urgency.off ? FLucideIcons.bellOff : AppIcons.reminder,
    submenu: [
      FItemGroup(
        children: [
          pick('Default', switch (c.kind) {
            CalendarKind.tasks => 'Based on each to-do’s flag',
            CalendarKind.holidays || CalendarKind.subscription => 'Quiet, in the morning summary',
            CalendarKind.device => 'Off (its own app notifies you)',
            CalendarKind.events || CalendarKind.caldav => 'Urgent with a time, normal all day',
          }, null),
        ],
      ),
      FItemGroup(children: [for (final u in Urgency.values.reversed) pick(u.label, u.detail, u)]),
    ],
  );
}

/// The editor's Reminder and, for an event of the vault's, its Urgency ([hasUrgency]: an event an
/// account or the device keeps has no place for it).
List<Widget> eventAlertRows(
  CalBook state,
  CalEvent e, {
  required bool hasUrgency,
  required ValueChanged<CalEvent> onChange,
}) {
  final days = e.allDay && !isDeviceId(e.calendar);
  final usual = AlertCalendar(
    const [],
    level: state.alertLevel(e.calendar),
  ).urgencyOf(e.copyWith(urgency: null));
  return [
    PickerRow(
      icon: AppIcons.reminder,
      label: 'Reminder',
      value: days
          ? dayReminderLabel(e.daysBefore)
          : e.reminder == null
          ? 'None'
          : reminderLabel(e.reminder!),
      menu: () => days
          ? dayReminderMenu(e.daysBefore, (m) => onChange(e.copyWith(reminder: m)))
          : reminderMenu(e.reminder, (m) => onChange(e.copyWith(reminder: m))),
    ),
    if (hasUrgency)
      PickerRow(
        icon: AppIcons.urgency,
        label: 'Urgency',
        value: e.urgency?.label ?? '${usual.label} (calendar)',
        menu: () => _urgencyMenu(e.urgency, usual, (u) => onChange(e.copyWith(urgency: u))),
      ),
  ];
}

List<FItemGroupMixin> _urgencyMenu(Urgency? current, Urgency usual, ValueChanged<Urgency?> onPick) => [
  FItemGroup(
    children: [
      MenuAction(
        key: const Key('urgency-calendar'),
        title: 'As Its Calendar',
        subtitle: usual.label,
        checked: current == null,
        onPress: () => onPick(null),
      ),
    ],
  ),
  FItemGroup(
    children: [
      for (final u in Urgency.values.reversed)
        MenuAction(
          key: Key('urgency-${u.name}'),
          title: u.label,
          subtitle: u.detail,
          checked: current == u,
          onPress: () => onPick(u),
        ),
    ],
  ),
];
