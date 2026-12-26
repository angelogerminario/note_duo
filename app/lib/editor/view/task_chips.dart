import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'display_builder.dart';

/// A task's Tasks fields (`📅 2026-11-30`, `⏫`, `🔁 every week`) as badges away from the
/// caret (internal EDITOR §6, Task row): each field's source range becomes one widget in the
/// display. The caret's block shows the raw line.
List<Replacement> taskFieldBadges(String text, {required bool open, LocalDate? today}) {
  final now = today ?? dayToday();
  return [
    for (final f in taskFieldSpans(text))
      (from: f.start, to: f.end, widget: TaskFieldChip(field: f, today: now, open: open)),
  ];
}

/// This day, on this device.
LocalDate dayToday() {
  final now = DateTime.now();
  return LocalDate(now.year, now.month, now.day);
}

/// One Tasks field as a badge, a little shorter than its line (neighbouring rows' stay apart): an
/// overdue due date of an open task is destructive.
class TaskFieldChip extends StatelessWidget {
  const TaskFieldChip({super.key, required this.field, required this.today, required this.open});

  final TaskFieldSpan field;
  final LocalDate today;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = describeTaskField(field, today);
    final overdue = open && field.kind == TaskFieldKind.due && field.date!.compareTo(today) < 0;
    // Taps go through to the editor: the caret comes to the line, which shows the source.
    return IgnorePointer(
      child: IconBadge(
        icon: icon,
        label: label,
        variant: overdue ? .destructive : .secondary,
        padding: EdgeInsets.symmetric(horizontal: context.tokens.gap, vertical: context.tokens.gap / 4),
      ),
    );
  }
}

/// A field's icon and words (`Today`, `Nov 30`, `High`, `every week`).
(IconData, String) describeTaskField(TaskFieldSpan f, LocalDate today) => switch (f.kind) {
  TaskFieldKind.due => (FLucideIcons.calendar, taskDateLabel(f.date!, today)),
  TaskFieldKind.scheduled => (FLucideIcons.hourglass, taskDateLabel(f.date!, today)),
  TaskFieldKind.start => (FLucideIcons.planeTakeoff, taskDateLabel(f.date!, today)),
  TaskFieldKind.done => (FLucideIcons.check, taskDateLabel(f.date!, today)),
  TaskFieldKind.created => (FLucideIcons.circlePlus, taskDateLabel(f.date!, today)),
  TaskFieldKind.cancelled => (FLucideIcons.circleX, taskDateLabel(f.date!, today)),
  TaskFieldKind.recurrence => (FLucideIcons.repeat, f.rule ?? ''),
  TaskFieldKind.reminder => (
    FLucideIcons.alarmClock,
    [taskDateLabel(f.date!, today), if (f.minutes case final m?) _clock(m)].join(', '),
  ),
  TaskFieldKind.priority => switch (f.priority!) {
    TaskPriority.highest => (FLucideIcons.chevronsUp, 'Highest'),
    TaskPriority.high => (FLucideIcons.chevronUp, 'High'),
    TaskPriority.medium => (FLucideIcons.chevronUp, 'Medium'),
    TaskPriority.low => (FLucideIcons.chevronDown, 'Low'),
    TaskPriority.lowest || TaskPriority.normal => (FLucideIcons.chevronsDown, 'Lowest'),
  },
};

/// `14:30`, from minutes after midnight.
String _clock(int m) => '${'${m ~/ 60}'.padLeft(2, '0')}:${'${m % 60}'.padLeft(2, '0')}';

/// `Today`, `Tomorrow`, `Yesterday`, `30 Nov`, or `30 Nov 2027` in another year.
String taskDateLabel(LocalDate d, LocalDate today) {
  final days = DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime.utc(today.year, today.month, today.day));
  return switch (days.inDays) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    _ => abbreviatedDate(DateTime(d.year, d.month, d.day), thisYear: today.year),
  };
}
