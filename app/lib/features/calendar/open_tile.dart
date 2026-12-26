import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart' show newTodo;
import 'cal_model.dart';
import 'cal_state.dart';
import 'event_editor.dart';
import 'quick_new.dart';

/// What the open month's days answer, shared by its pages: the day "New" is open beside (with
/// room) and the popovers' tap group.
class OpenTaps {
  const OpenTaps({
    required this.phone,
    required this.groupId,
    required this.creating,
    required this.onCreating,
  });

  final bool phone;
  final Object groupId;
  final DateTime? creating;
  final ValueChanged<DateTime?> onCreating;
}

/// A day of the open month and its taps round its tile ([tile], told whether a task is dragged over
/// it). A phone: a tap shows it in the view under the month (the month folding onto its week; Day
/// under Tasks), a long press a new event. With room: a tap picks it and opens "New" beside it, "+N
/// more" shows it in the view under the month, a task dropped on it moves there. Another month's
/// day is picked where it is (the month shown stays).
class OpenTile extends StatelessWidget {
  const OpenTile({super.key, required this.day, required this.month, required this.taps, required this.tile});

  final DateTime day, month;
  final OpenTaps taps;
  final Widget Function(bool dropping, VoidCallback dayView) tile;

  void _pick(CalState state) => state
    ..selectDay(day)
    ..showMonth(month);

  /// The day in the view the month was opened over.
  void _dayView(CalState state) {
    _pick(state);
    final under = taps.phone ? state.under : state.wideUnder;
    state.showView(under, wide: !taps.phone);
  }

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), d = day, phone = taps.phone;
    Widget cell(bool dropping) => GestureDetector(
      key: Key('pill-day-${d.month}-${d.day}'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (phone) return _dayView(state);
        _pick(state);
        taps.onCreating(d);
      },
      onLongPress: phone ? () => openEventEditor(context, day: d) : null,
      child: tile(dropping, () => _dayView(state)),
    );
    if (phone) return cell(false);
    return DragTarget<Task>(
      onAcceptWithDetails: (drop) => moveToDay(context, drop.data, d),
      builder: (context, candidates, _) => NewBeside(day: d, taps: taps, child: cell(candidates.isNotEmpty)),
    );
  }
}

/// [task], dropped on [day], moves there; a toast says it.
void moveToDay(BuildContext context, Task task, DateTime day) {
  CalScope.read(context).moveTask(task, day);
  showFToast(
    context: context,
    title: Text('“${task.title}” moved to ${shortDay(day)}'),
    duration: const Duration(seconds: 2),
  );
}

/// [child], a day's, with "New" ([QuickNew]) beside it while [OpenTaps.creating] is that [day]
/// ([under]: below it, a day of Week's row).
class NewBeside extends StatefulWidget {
  const NewBeside({
    super.key,
    required this.day,
    required this.taps,
    this.under = false,
    required this.child,
  });

  final DateTime day;
  final OpenTaps taps;
  final bool under;
  final Widget child;

  @override
  State<NewBeside> createState() => _NewBesideState();
}

class _NewBesideState extends State<NewBeside> {
  bool get _shown => widget.taps.creating != null && sameDay(widget.taps.creating!, widget.day);

  /// One function for good, not a new one a build: forui takes a new one for a change, and a change
  /// while the popover fades out (the calendar redrawn by a save) left it there, unseen but in the
  /// way of taps.
  void _change(bool show) {
    if (!show && _shown) widget.taps.onCreating(null);
  }

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), taps = widget.taps, under = widget.under;
    return FPopover(
      control: .lifted(shown: _shown, onChange: _change),
      groupId: taps.groupId,
      popoverAnchor: under ? Alignment.topCenter : Alignment.topLeft,
      childAnchor: under ? Alignment.bottomCenter : Alignment.topRight,
      constraints: const FPortalConstraints(minWidth: 300, maxWidth: 300),
      popoverBuilder: (_, _) => CalScope(
        state: state,
        child: QuickNew(
          day: widget.day,
          groupId: taps.groupId,
          onClose: () => taps.onCreating(null),
          onMore: (event, task) {
            taps.onCreating(null);
            event != null
                ? openEventEditor(context, draft: event)
                : newTodo(context, title: task!.title, listTitle: task.listTitle, due: task.due);
          },
        ),
      ),
      child: widget.child,
    );
  }
}
