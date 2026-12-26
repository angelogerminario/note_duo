import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'open_tile.dart';

/// Week's seven days as places over it, each its whole column: a to-do (one of the sidebar's) dropped
/// there moves to that day, and "New" opens under its name ([names] high; not in the strip itself: it
/// would scroll to show the words typed). They take nothing else: taps, drags and scrolls go to what
/// is under them.
class WeekPlaces extends StatelessWidget {
  const WeekPlaces({super.key, required this.taps, required this.names});

  final OpenTaps taps;
  final double names;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: CalScope.of(context).week.firstDay,
    builder: (context, first, _) => first == null
        ? const SizedBox.shrink()
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(child: _Drop(addDays(first, i))),
                      NewBeside(
                        key: ValueKey(addDays(first, i)),
                        day: addDays(first, i),
                        taps: taps,
                        under: true,
                        child: SizedBox(height: names, width: double.infinity),
                      ),
                    ],
                  ),
                ),
            ],
          ),
  );
}

class _Drop extends StatelessWidget {
  const _Drop(this.day);

  final DateTime day;

  @override
  Widget build(BuildContext context) => DragTarget<Task>(
    key: Key('week-drop-${day.month}-${day.day}'),
    onWillAcceptWithDetails: (_) => CalScope.read(context).canEditTasks,
    onAcceptWithDetails: (drop) => moveToDay(context, drop.data, day),
    builder: (context, over, _) => over.isEmpty
        ? const SizedBox.expand()
        : IgnorePointer(child: ColoredBox(color: context.theme.colors.primary.withValues(alpha: 0.14))),
  );
}
