import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart' show TaskReminder;
import 'package:planner/planner.dart';

import '../design/design.dart';

/// When a to-do reminds, a row under Remind Me in its editor: the day and the time, side by side, or
/// one over the other where they don't fit.
class ReminderWhen extends StatelessWidget with FTileMixin {
  const ReminderWhen({super.key, required this.value, required this.morning, required this.onChange});

  final TaskReminder value;

  /// The time of one without its own (minutes into the day).
  final int morning;
  final ValueChanged<TaskReminder> onChange;

  @override
  Widget build(BuildContext context) {
    final day = value.day, minutes = value.minutes ?? morning;
    final fields = [
      FDateField.calendar(
        key: const Key('remind-day'),
        format: (_, d, _) => fullDay(d),
        selectionControl: .liftedSingle(
          value: DateTime.utc(day.year, day.month, day.day),
          toggleable: false,
          onChange: (d) {
            if (d != null) onChange((day: localDateOf(d), minutes: minutes));
          },
        ),
      ),
      FTimeField.picker(
        key: const Key('remind-time'),
        minuteInterval: 5,
        control: .lifted(
          time: FTime(minutes ~/ 60, minutes % 60),
          onChange: (t) {
            if (t != null) onChange((day: day, minutes: t.hour * 60 + t.minute));
          },
        ),
      ),
    ];
    final gap = context.tokens.gap;
    return FTile.raw(
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 300 * MediaQuery.textScalerOf(context).scale(1)
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: fields)
            : Row(
                spacing: gap,
                // The day's words are the longer.
                children: [
                  Expanded(flex: 3, child: fields.first),
                  Expanded(flex: 2, child: fields.last),
                ],
              ),
      ),
    );
  }
}
