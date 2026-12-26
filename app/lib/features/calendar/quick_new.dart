import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'common.dart';
import 'device_writes.dart';

/// A new to-do begun here, for the To-do editor (More Options): its words, list and day.
typedef TaskDraft = ({String title, String? listTitle, DateTime? due});

/// "New" beside a day of the month, with room: Event or To-do on forui's tabs. An event: its
/// name, the day, from → to (or all day), its calendar; a to-do: its words and list. Add saves,
/// More options opens the whole editor with what was typed ([onMore]), ✕ closes. [groupId] is the
/// popover's: the time pickers' and menus' own popovers count as inside it.
class QuickNew extends StatefulWidget {
  const QuickNew({
    super.key,
    required this.day,
    required this.groupId,
    required this.onClose,
    required this.onMore,
  });

  final DateTime day;
  final Object groupId;
  final VoidCallback onClose;
  final void Function(CalEvent? event, TaskDraft? task) onMore;

  @override
  State<QuickNew> createState() => _QuickNewState();
}

class _QuickNewState extends State<QuickNew> {
  final _title = TextEditingController();
  late FTime _start = _firstHour(), _end = FTime((_start.hour + 1).clamp(0, 23), _start.minute);
  bool _allDay = false, _task = false;
  late String _calendar = CalScope.read(context).eventCalendars.first.id;
  late String _list = CalScope.read(context).taskLists.firstOrNull?.id ?? taskListId(firstListTitle);

  /// Today the next whole hour, another day 10:00.
  FTime _firstHour() {
    final now = CalScope.read(context).now;
    return sameDay(widget.day, now) ? FTime((now.hour + 1).clamp(0, 22)) : const FTime(10);
  }

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  CalEvent _event(CalBook state) {
    final d = dayOnly(widget.day);
    DateTime at(FTime t) => DateTime(d.year, d.month, d.day, t.hour, t.minute);
    var end = at(_end);
    if (!end.isAfter(at(_start))) end = end.add(const Duration(days: 1));
    return CalEvent(
      id: '',
      calendar: _calendar,
      title: _title.text.trim(),
      start: _allDay ? d : at(_start),
      end: _allDay ? d : end,
      allDay: _allDay,
      reminder: _allDay ? null : state.alerts.reminder,
    );
  }

  TaskDraft _taskDraft() =>
      (title: _title.text.trim(), listTitle: taskListTitle(_list), due: dayOnly(widget.day));

  void _save() {
    final state = CalScope.read(context), title = _title.text.trim();
    if (title.isEmpty) return;
    _task
        ? state.addTask(title, listTitle: taskListTitle(_list), due: dayOnly(widget.day))
        : state.saveEvent(_event(state));
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), tokens = context.tokens, colors = context.theme.colors;
    final d = widget.day;
    final target = state.calendarOf(_task ? _list : _calendar);
    final choices = _task
        ? (state.taskLists.isEmpty ? [state.calendarOf(_list)] : state.taskLists)
        : state.calendarsFor(null);
    return Padding(
      key: const Key('quick-new'),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Expanded(child: Text(longDay(d), style: context.text.md.semiBold)),
              toolbarTip('Close', FButton.icon(
                key: const Key('quick-close'),
                variant: .ghost,
                semanticsLabel: 'Close',
                onPress: widget.onClose,
                child: const Icon(AppIcons.close),
              )),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                // To-dos only while To-do.md can be written.
                if (state.canEditTasks)
                  FTabs(
                    key: const Key('quick-kind'),
                    control: .lifted(
                      motion: tabsMotion,
                      index: _task ? 1 : 0,
                      onChange: (i) => setState(() => _task = i == 1),
                    ),
                    children: const [
                      FTabEntry(label: Text('Event'), child: SizedBox.shrink()),
                      FTabEntry(label: Text('To-do'), child: SizedBox.shrink()),
                    ],
                  ),
                FTextField(
                  key: const Key('quick-title'),
                  control: .managed(controller: _title),
                  autofocus: true,
                  hint: _task ? 'What to do' : 'Event name',
                  textInputAction: TextInputAction.done,
                  onSubmit: (_) => _save(),
                ),
                if (!_task) ...[
                  if (!_allDay)
                    Row(
                      spacing: 6,
                      children: [
                        Expanded(
                          child: FTimeField.picker(
                            key: const Key('quick-start'),
                            minuteInterval: 5,
                            groupId: widget.groupId,
                            control: .lifted(time: _start, onChange: _startChanged),
                          ),
                        ),
                        Icon(FLucideIcons.arrowRight, size: 14, color: colors.mutedForeground),
                        Expanded(
                          child: FTimeField.picker(
                            key: const Key('quick-end'),
                            minuteInterval: 5,
                            groupId: widget.groupId,
                            control: .lifted(time: _end, onChange: (t) => setState(() => _end = t ?? _end)),
                          ),
                        ),
                      ],
                    ),
                  FCheckbox(
                    key: const Key('quick-all-day'),
                    label: const Text('All Day'),
                    value: _allDay,
                    onChange: (v) => setState(() => _allDay = v),
                  ),
                ],
                // forui's select, not the app's menu: its list is in the popover's tap group, so
                // a pick doesn't close the popover.
                FSelect<String>.rich(
                  key: Key(_task ? 'quick-list' : 'quick-calendar'),
                  format: (id) => state.calendarOf(id).name,
                  contentGroupId: widget.groupId,
                  control: .lifted(
                    value: target.id,
                    onChange: (id) => id == null ? null : setState(() => _task ? _list = id : _calendar = id),
                  ),
                  prefixBuilder: (context, style, variants) => Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12),
                    child: ColorDot(target.color.on(context), size: 8),
                  ),
                  children: [
                    for (final c in choices)
                      FSelectItemMixin.item<String>(
                        prefix: ColorDot(c.color.on(context), size: 8),
                        title: Text(c.name),
                        value: c.id,
                      ),
                  ],
                ),
                Row(
                  spacing: tokens.gap,
                  children: [
                    toolbarTip('More Options', FButton.icon(
                      key: const Key('quick-more'),
                      variant: .ghost,
                      semanticsLabel: 'More Options',
                      onPress: () =>
                          _task ? widget.onMore(null, _taskDraft()) : widget.onMore(_event(state), null),
                      child: const Icon(AppIcons.options),
                    )),
                    const Spacer(),
                    FButton(
                      key: const Key('quick-save'),
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: _title.text.trim().isEmpty ? null : _save,
                      child: Text(_task ? 'Add To-do' : 'Add Event'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _startChanged(FTime? t) => setState(() {
    if (t == null) return;
    final length = (_end.hour * 60 + _end.minute) - (_start.hour * 60 + _start.minute);
    _start = t;
    final end = (t.hour * 60 + t.minute + (length > 0 ? length : 60)).clamp(0, 23 * 60 + 55);
    _end = FTime(end ~/ 60, end % 60);
  });
}
