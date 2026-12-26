import 'package:duo_ui/duo_ui.dart' show FLucideIcons;
import 'package:flutter/widgets.dart';

import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_types.dart';

/// A calendar known only by its id (an event's whose calendar isn't listed): its kind and a
/// name from the id.
Calendar calendarById(String id) => Calendar(
  id: id,
  name:
      taskListTitle(id) ??
      (isHolidaysId(id)
          ? id.substring(9)
          : isFeedId(id)
          ? id.substring(5)
          : isDeviceId(id)
          ? id.substring(7)
          : isCalDavId(id)
          ? Uri.decodeComponent(id.split('/').where((s) => s.isNotEmpty).last)
          : id.split('/').last),
  color: taskListTitle(id) != null ? todoListColor : defaultEventColor,
  kind: taskListTitle(id) != null
      ? CalendarKind.tasks
      : isHolidaysId(id)
      ? CalendarKind.holidays
      : isFeedId(id)
      ? CalendarKind.subscription
      : isDeviceId(id)
      ? CalendarKind.device
      : isCalDavId(id)
      ? CalendarKind.caldav
      : CalendarKind.events,
);

/// The device's accounts as the sidebar's groups (internal 1111), each with its calendars: by
/// the account's id, named as the system names it (`iCloud`, an address, `On My iPhone`).
List<({String id, CalGroup group})> deviceGroups(DeviceData device) => [
  for (final a in deviceAccounts(device.calendars))
    (
      id: a.id,
      group: (
        name: a.name,
        icon: accountIcon(a.kind),
        calendars: [
          for (final c in a.calendars)
            Calendar(
              id: deviceCalendarId(c.id),
              name: c.name,
              color: c.color,
              kind: CalendarKind.device,
              writable: c.writable,
            ),
        ],
      ),
    ),
];

/// The CalDAV accounts as the sidebar's groups (internal 1128), each with its calendars in the
/// server's order (then by name); a calendar's colour its server's, else blue.
List<({String id, CalGroup group})> calDavGroups(
  List<CalDavAccount> accounts,
  Map<String, CalDavAccountData> data,
) => [
  for (final a in accounts)
    (
      id: a.id,
      group: (
        name: a.name,
        icon: switch (a.kind) {
          CalDavKind.icloud => FLucideIcons.cloud,
          CalDavKind.fastmail => FLucideIcons.mail,
          CalDavKind.nextcloud => FLucideIcons.server,
          CalDavKind.other => FLucideIcons.atSign,
        },
        calendars: [
          for (final c
              in [...?data[a.id]?.calendars]..sort(
                (x, y) => (x.order ?? 1 << 30) != (y.order ?? 1 << 30)
                    ? (x.order ?? 1 << 30).compareTo(y.order ?? 1 << 30)
                    : x.name.toLowerCase().compareTo(y.name.toLowerCase()),
              ))
            Calendar(
              id: calDavCalendarId(a.id, c.uri),
              name: c.name,
              color: c.color == null
                  ? defaultEventColor
                  : '#${(c.color! & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
              kind: CalendarKind.caldav,
              writable: c.writable,
            ),
        ],
      ),
    ),
];

/// An account's icon by its kind.
IconData accountIcon(String kind) => switch (kind) {
  'icloud' => FLucideIcons.cloud,
  'exchange' => FLucideIcons.building2,
  'caldav' => FLucideIcons.atSign,
  'subscribed' => FLucideIcons.rss,
  'birthdays' => FLucideIcons.cake,
  'local' => FLucideIcons.smartphone,
  _ => FLucideIcons.calendarDays,
};
