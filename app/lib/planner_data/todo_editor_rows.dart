import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../design/design.dart';
import 'todo_state.dart';

// The to-do editor's rows (TodoEditor), one line each as Settings' rows.

/// One of the Day row's choices: a day, none, or a calendar to pick one on (`pick`).
typedef _Day = ({String id, String label, DateTime? day, bool pick});

/// The to-do's day: a menu of Today, Tomorrow, Next Week, the day picked when it is another,
/// Pick a Day… ([onPick]) and None.
class DayRow extends StatelessWidget with FTileMixin {
  const DayRow({
    super.key,
    required this.today,
    required this.due,
    required this.onChange,
    required this.onPick,
  });

  final DateTime today;
  final DateTime? due;
  final ValueChanged<DateTime?> onChange;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final due = this.due;
    final near = <_Day>[
      (id: 'Today', label: 'Today', day: today, pick: false),
      (id: 'Tomorrow', label: 'Tomorrow', day: addDays(today, 1), pick: false),
      (id: 'Next Week', label: 'Next Week', day: nextWeek(today), pick: false),
    ];
    const none = (id: 'None', label: 'None', day: null, pick: false);
    final value = due == null
        ? none
        : near.where((d) => sameDay(d.day!, due)).firstOrNull ??
              (id: 'picked', label: dayWords(due, today), day: due, pick: false);
    return SettingsChoice<_Day>(
      id: 'due',
      icon: AppIcons.day,
      title: 'Day',
      value: value,
      values: [
        ...near,
        if (value.id == 'picked') value,
        (id: 'pick', label: 'Pick a Day…', day: null, pick: true),
        none,
      ],
      label: (d) => d.label,
      itemId: (d) => d.id,
      onChanged: (d) => d.pick ? onPick() : onChange(d.day),
    );
  }
}

/// The calendar under the Day row, for a day of its own; made smaller where it doesn't fit.
class DayCalendar extends StatelessWidget with FTileMixin {
  const DayCalendar({super.key, required this.today, required this.due, required this.onChange});

  final DateTime today;
  final DateTime? due;
  final ValueChanged<DateTime> onChange;

  @override
  Widget build(BuildContext context) => FTile.raw(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: FCalendar.grid(
        selectionControl: .liftedSingle(
          value: due == null ? null : DateTime.utc(due!.year, due!.month, due!.day),
          toggleable: false,
          onChange: (d) {
            if (d != null) onChange(DateTime(d.year, d.month, d.day));
          },
        ),
        control: FGridCalendarControl(today: DateTime.utc(today.year, today.month, today.day)),
      ),
    ),
  );
}

/// A row of text (the link, the place): what it is, else "Add"; a tap makes it a field,
/// which goes when it is left. [onDone]: left, or Return.
class TextRow extends StatefulWidget with FTileMixin {
  const TextRow({
    super.key,
    required this.icon,
    required this.title,
    required this.controller,
    this.show,
    this.keyboard,
    required this.onDone,
  });

  final IconData icon;
  final String title;
  final TextEditingController controller;

  /// The text as the row shows it (a link without its scheme).
  final String Function(String text)? show;
  final TextInputType? keyboard;
  final VoidCallback onDone;

  @override
  State<TextRow> createState() => _TextRowState();
}

class _TextRowState extends State<TextRow> {
  late final _focus = FocusNode(debugLabel: widget.title)..addListener(_focused);
  bool _editing = false, _had = false;

  void _focused() {
    if (_focus.hasFocus) {
      _had = true;
    } else if (_had && mounted) {
      _had = false;
      widget.onDone();
      setState(() => _editing = false);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return FTile.raw(
        child: FTextField(
          control: .managed(controller: widget.controller),
          focusNode: _focus,
          autofocus: true,
          hint: widget.title,
          autocorrect: false,
          keyboardType: widget.keyboard,
          textInputAction: TextInputAction.done,
          prefixBuilder: (context, style, variants) =>
              FTextField.prefixIconBuilder(context, style, variants, Icon(widget.icon)),
          onSubmit: (_) => _focus.unfocus(),
          onTapOutside: (_) => _focus.unfocus(),
        ),
      );
    }
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final text = widget.controller.text.trim();
        return FTile(
          prefix: Icon(widget.icon),
          title: Text(widget.title),
          details: Text(
            text.isEmpty ? 'Add' : widget.show?.call(text) ?? text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onPress: () => setState(() => _editing = true),
        );
      },
    );
  }
}

/// The notes of a to-do or an event, in a box of their own under its rows.
class NotesField extends StatelessWidget {
  const NotesField({super.key, required this.controller, required this.focus});

  final TextEditingController controller;
  final FocusNode focus;

  @override
  Widget build(BuildContext context) => FTextField(
    control: .managed(controller: controller),
    focusNode: focus,
    hint: 'Notes',
    keyboardType: TextInputType.multiline,
    textInputAction: TextInputAction.newline,
    minLines: 4,
    maxLines: 10,
    onTapOutside: (_) => focus.unfocus(),
  );
}
