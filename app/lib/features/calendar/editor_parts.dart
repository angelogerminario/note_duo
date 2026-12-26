import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_model.dart';
import 'common.dart';

/// A row of an editor, one of Settings' ([SettingsChoice]) with a menu of the app's own (groups,
/// words under a choice): its icon and name, the value ([leading] before it), a chevron.
class PickerRow extends StatelessWidget with FTileMixin {
  const PickerRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.menu,
    this.leading,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget? leading;
  final List<FItemGroupMixin> Function() menu;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (row) => FTile(
      key: Key('picker-$label'),
      prefix: Icon(icon),
      title: Text(label),
      details: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ?leading,
          Flexible(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
      suffix: const Icon(FLucideIcons.chevronsUpDown),
      onPress: () => showMenuOverlay(context: row, key: Key('menu-$label'), menu: menu()),
    ),
  );
}

/// A row that says a day or the hours; a tap unfolds what changes them under it ([open]).
class UnfoldRow extends StatelessWidget with FTileMixin {
  const UnfoldRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.open,
    required this.onPress,
  });

  final IconData icon;
  final String title, value;
  final bool open;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => FTile(
    prefix: Icon(icon),
    title: Text(title),
    details: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
    suffix: Icon(open ? FLucideIcons.chevronUp : FLucideIcons.chevronDown),
    onPress: onPress,
  );
}

/// An event's hours under their row: when it starts and ends, on the device's clock.
class HoursRow extends StatelessWidget with FTileMixin {
  const HoursRow({
    super.key,
    required this.start,
    required this.end,
    required this.onStart,
    required this.onEnd,
  });

  final DateTime start, end;
  final ValueChanged<FTime> onStart, onEnd;

  @override
  Widget build(BuildContext context) => FTile.raw(
    child: Row(
      spacing: context.tokens.gap,
      children: [
        for (final (key, label, time, onChange) in [
          ('event-start', 'Starts', start, onStart),
          ('event-end', 'Ends', end, onEnd),
        ])
          Expanded(
            child: FTimeField.picker(
              key: Key(key),
              label: Text(label),
              minuteInterval: 5,
              control: .lifted(
                time: FTime.fromDateTime(time),
                onChange: (t) => t == null ? null : onChange(t),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The calendars [calendars] in a menu, [current] checked; [onNew]: a "New Calendar…" after
/// them.
List<FItemGroupMixin> calendarMenu(
  BuildContext context,
  List<Calendar> calendars,
  String current,
  ValueChanged<String> onPick, {
  VoidCallback? onNew,
}) => [
  FItemGroup(
    children: [
      for (final c in calendars)
        MenuAction(
          key: Key('pick-${c.id}'),
          leading: ColorDot(c.color.on(context)),
          title: c.name,
          checked: c.id == current,
          onPress: () => onPick(c.id),
        ),
    ],
  ),
  if (onNew != null)
    FItemGroup(
      children: [
        MenuAction(
          key: const Key('new-calendar'),
          leading: const Icon(AppIcons.add),
          title: 'New Calendar…',
          onPress: onNew,
        ),
      ],
    ),
];

List<FItemGroupMixin> repeatMenu(DateTime start, Repeat current, ValueChanged<Repeat> onPick) => [
  FItemGroup(
    children: [
      for (final r in Repeat.values)
        MenuAction(
          key: Key('repeat-${r.name}'),
          title: r.label(start),
          checked: r == current,
          onPress: () => onPick(r),
        ),
    ],
  ),
];

List<FItemGroupMixin> reminderMenu(int? current, ValueChanged<int?> onPick) => [
  FItemGroup(
    children: [
      MenuAction(
        key: const Key('reminder-none'),
        title: 'None',
        checked: current == null,
        onPress: () => onPick(null),
      ),
    ],
  ),
  FItemGroup(
    children: [
      for (final m in reminderChoices)
        MenuAction(
          key: Key('reminder-$m'),
          title: reminderLabel(m),
          checked: current == m,
          onPress: () => onPick(m),
        ),
    ],
  ),
];

/// An all-day event's reminders, in the morning: [onPick] gets minutes (whole days), null on the
/// day itself.
List<FItemGroupMixin> dayReminderMenu(int current, ValueChanged<int?> onPick) => [
  FItemGroup(
    children: [
      for (final d in const [0, 1, 2, 7])
        MenuAction(
          key: Key('reminder-days-$d'),
          title: dayReminderLabel(d),
          checked: current == d,
          onPress: () => onPick(d == 0 ? null : d * Duration.minutesPerDay),
        ),
    ],
  ),
];

/// The colours: the calendar's ([calendar]: a name or `#RRGGBB`), then each.
List<FItemGroupMixin> colorMenu(
  BuildContext context,
  String calendar,
  CalColor? current,
  ValueChanged<CalColor?> onPick,
) => [
  FItemGroup(
    children: [
      MenuAction(
        key: const Key('color-calendar'),
        leading: ColorDot(calendar.on(context)),
        title: 'The calendar’s',
        checked: current == null,
        onPress: () => onPick(null),
      ),
    ],
  ),
  FItemGroup(
    children: [
      for (final c in CalColor.values)
        MenuAction(
          key: Key('color-${c.name}'),
          leading: ColorDot(c.name.on(context)),
          title: c.label,
          checked: c == current,
          onPress: () => onPick(c),
        ),
    ],
  ),
];

/// The last day a repeating event is on: for ever, the day set, or one to pick ([onPickDay]).
List<FItemGroupMixin> untilMenu(
  DateTime? until, {
  required VoidCallback onForever,
  required VoidCallback onPickDay,
}) => [
  FItemGroup(
    children: [
      MenuAction(
        key: const Key('until-forever'),
        title: 'Forever',
        checked: until == null,
        onPress: onForever,
      ),
      if (until != null) MenuAction(title: fullDay(until), checked: true, onPress: onPickDay),
      MenuAction(key: const Key('until-pick'), title: 'Pick a Day…', onPress: onPickDay),
    ],
  ),
];
