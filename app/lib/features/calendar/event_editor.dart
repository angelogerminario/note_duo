import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show DayCalendar, NotesField, TextRow, shortLink;
import 'cal_manage.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'caldav_writes.dart';
import 'common.dart';
import 'device_writes.dart';
import 'editor_parts.dart';
import 'event_alerts.dart';
import 'event_save.dart';

/// Opens the editor (a sheet on a phone, a window with room): [o]'s event at that time, or a
/// new one ([draft]: begun elsewhere, "New event" beside a day; else on [day], from [start]
/// to [end] when known: a drag in the hours). Closed with words not saved, by a swipe or a tap
/// beside it, it asks whether they go; if not, it opens again with them.
Future<void> openEventEditor(
  BuildContext context, {
  Occurrence? o,
  CalEvent? draft,
  DateTime? day,
  DateTime? start,
  DateTime? end,
}) async {
  final state = CalScope.read(context);
  final from = start ?? (day ?? state.day).add(const Duration(hours: 10));
  var shown =
      o?.alone ??
      draft ??
      CalEvent(
        id: '',
        calendar: state.eventCalendars.first.id,
        title: '',
        start: from,
        end: end ?? from.add(const Duration(hours: 1)),
        reminder: state.alerts.reminder,
      );
  var color = CalColor.named(state.byId[shown.series ?? shown.id]?.color ?? shown.color);
  // The app's own pages: what the editor was opened from (an event's details) may be gone when it
  // opens again.
  final at = Navigator.of(context).context;
  final left = _Left(color);
  while (true) {
    await openPanel<void>(
      at,
      title: o == null ? 'New Event' : 'Edit Event',
      (panel) => CalScope(
        state: state,
        child: _Editor(start: shown, color: color, o: o, left: left),
      ),
    );
    final unsaved = left.unsaved?.call();
    if (unsaved == null || !at.mounted) return;
    final question = o == null ? 'Discard this event?' : 'Discard your changes?';
    if (await askDiscard(at, id: 'event', question: question) || !at.mounted) return;
    (event: shown, :color) = unsaved;
  }
}

/// An event as typed, its colour beside it (a repeating one's is its series').
typedef _Typed = ({CalEvent event, CalColor? color});

/// What an editor closed without Save or Cancel leaves: its words, null when there is nothing to lose.
class _Left {
  _Left(this.color);

  /// The colour the event had.
  final CalColor? color;
  _Typed? Function()? unsaved;
}

/// What is unfolded under its row.
enum _Unfolded { day, lastDay, hours, until }

class _Editor extends StatefulWidget {
  const _Editor({required this.start, required this.color, this.o, required this.left});

  /// The event as it opens (a repeating one's: at [o]'s time).
  final CalEvent start;

  /// The colour (null: the calendar's): a repeating event's is its series'.
  final CalColor? color;
  final Occurrence? o;
  final _Left left;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late CalEvent _e = widget.start;
  late final _title = TextEditingController(text: _e.title);
  late final _place = TextEditingController(text: _e.location ?? '');
  late final _link = TextEditingController(text: _e.link ?? '');
  late final _notes = TextEditingController(text: _e.notes ?? '');

  final _notesFocus = FocusNode(debugLabel: 'notes');

  late CalColor? _color = widget.color;
  _Unfolded? _unfolded;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    widget.left.unsaved = () => _unsaved ? (event: _edited, color: _color) : null;
  }

  @override
  void dispose() {
    final last = widget.left.unsaved?.call();
    widget.left.unsaved = () => last;
    for (final c in [_title, _place, _link, _notes]) {
      c.dispose();
    }
    _notesFocus.dispose();
    super.dispose();
  }

  /// Whether closing now would lose something: words of a new event, any change to an old one.
  bool get _unsaved {
    if (widget.o case final o?) return changedBeyondColor(_edited, o) || _color != widget.left.color;
    return [_title, _place, _link, _notes].any((c) => c.text.trim().isNotEmpty);
  }

  /// Closed on purpose: saved, or let go.
  void _close() {
    widget.left.unsaved = null;
    _leave();
  }

  void _cancel(BuildContext button) => _unsaved
      ? askAtCancel(
          button,
          discard: widget.o == null ? 'Discard Event' : 'Discard Changes',
          onDiscard: _close,
        )
      : _close();

  void _leave() => (PanelScope.maybeOf(context)?.close ?? () => Navigator.of(context).pop())();

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  /// What the editor holds.
  CalEvent get _edited => _e.copyWith(
    title: _title.text.trim(),
    location: _text(_place),
    link: _text(_link),
    notes: _text(_notes),
  );

  void _save(BuildContext button) {
    if (_title.text.trim().isEmpty) return;
    saveEdited(button, CalScope.read(context), _edited, widget.o, color: _color, close: _close);
  }

  void _unfold(_Unfolded what) => setState(() => _unfolded = _unfolded == what ? null : what);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, state = CalScope.book(context);
    final series = widget.o == null ? null : state.byId[widget.o!.event.series ?? widget.o!.event.id];
    // A device event's repeat is the Calendar app's to change, a CalDAV series' too (internal
    // 1131); neither has a colour of its own.
    final onDevice = isDeviceId(_e.calendar) || isCalDavId(_e.calendar);
    final deviceSeries =
        state.deviceTime(_e.id)?.repeat != null ||
        (isCalDavId(_e.calendar) && widget.o != null && (series?.repeats ?? false));
    final name = _title.text.trim();
    return SingleChildScrollView(
      padding: EdgeInsets.all(tokens.padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tokens.padding,
        children: [
          // The header's part takes no room of its own here.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelTitle(
                widget.o == null ? 'New Event' : 'Edit Event',
                cancel: PanelAction('Cancel', _cancel, key: const Key('event-cancel')),
                done: PanelAction(
                  widget.o == null ? 'Add' : 'Save',
                  name.isEmpty ? null : _save,
                  key: const Key('event-save'),
                ),
              ),
              FTextField(
                key: const Key('event-title'),
                control: .managed(controller: _title),
                autofocus: widget.o == null && widget.start.title.isEmpty,
                hint: 'Name',
                textInputAction: TextInputAction.done,
              ),
            ],
          ),
          SettingsSection(
            children: [
              ..._whenRows(state),
              ..._repeatRows(state, deviceSeries: deviceSeries),
            ],
          ),
          SettingsSection(children: _calendarRows(state, onDevice: onDevice)),
          SettingsSection(
            children: eventAlertRows(
              state,
              _e,
              hasUrgency: !onDevice,
              onChange: (e) => setState(() => _e = e),
            ),
          ),
          SettingsSection(
            children: [
              TextRow(
                key: const Key('event-place'),
                icon: AppIcons.place,
                title: 'Place',
                controller: _place,
                onDone: () {},
              ),
              TextRow(
                key: const Key('event-link'),
                icon: AppIcons.link,
                title: 'Link',
                controller: _link,
                show: shortLink,
                keyboard: TextInputType.url,
                onDone: () {},
              ),
            ],
          ),
          NotesField(
            key: const Key('event-notes'),
            controller: _notes,
            focus: _notesFocus,
          ),
        ],
      ),
    );
  }

  /// The day (all day: the first and the last), the hours, and All Day; each unfolds under its row.
  List<Widget> _whenRows(CalBook state) {
    final overnight = !sameDay(_e.start, _e.end);
    Widget calendar(String key, DateTime day, ValueChanged<DateTime> onChange) => DayCalendar(
      key: Key(key),
      today: state.today,
      due: day,
      onChange: (d) {
        onChange(d);
        setState(() => _unfolded = null);
      },
    );
    return [
      UnfoldRow(
        key: const Key('event-day'),
        icon: FLucideIcons.calendarDays,
        title: _e.allDay ? 'Starts' : 'Day',
        value: fullDay(_e.start),
        open: _unfolded == _Unfolded.day,
        onPress: () => _unfold(_Unfolded.day),
      ),
      if (_unfolded == _Unfolded.day)
        calendar('event-day-calendar', _e.start, (d) => setState(() => _e = onDay(_e, d))),
      if (_e.allDay) ...[
        UnfoldRow(
          key: const Key('event-last-day'),
          icon: FLucideIcons.calendarCheck,
          title: 'Ends',
          value: fullDay(_e.end),
          open: _unfolded == _Unfolded.lastDay,
          onPress: () => _unfold(_Unfolded.lastDay),
        ),
        if (_unfolded == _Unfolded.lastDay)
          calendar(
            'event-last-day-calendar',
            _e.end,
            (d) => setState(() => _e = _e.copyWith(end: d.isBefore(_e.start) ? _e.start : d)),
          ),
      ] else ...[
        UnfoldRow(
          key: const Key('event-time'),
          icon: AppIcons.time,
          title: 'Time',
          value:
              '${context.clock(_e.start)} – '
              '${overnight ? '${weekdayShort[_e.end.weekday - 1]} ' : ''}${context.clock(_e.end)}',
          open: _unfolded == _Unfolded.hours,
          onPress: () => _unfold(_Unfolded.hours),
        ),
        if (_unfolded == _Unfolded.hours)
          HoursRow(
            start: _e.start,
            end: _e.end,
            onStart: (t) => setState(() => _e = withHours(_e, start: t)),
            onEnd: (t) => setState(() => _e = withHours(_e, end: t)),
          ),
      ],
      SettingsSwitch(
        switchKey: const Key('all-day'),
        icon: FLucideIcons.sun,
        title: 'All Day',
        value: _e.allDay,
        onChanged: (v) => setState(() {
          _unfolded = null;
          _e = state.withAllDay(_e, allDay: v);
        }),
      ),
    ];
  }

  /// Repeat and the last day it repeats on; not for a series the device or the CalDAV server keeps.
  List<Widget> _repeatRows(CalBook state, {required bool deviceSeries}) => [
    if (!deviceSeries)
      PickerRow(
        icon: AppIcons.repeats,
        label: 'Repeat',
        value: _e.repeat.label(_e.start),
        menu: () => repeatMenu(_e.start, _e.repeat, (r) => setState(() => _e = _e.copyWith(repeat: r))),
      ),
    if (_e.repeats && !deviceSeries) ...[
      PickerRow(
        icon: FLucideIcons.calendarX,
        label: 'Until',
        value: _e.until == null ? 'Forever' : fullDay(_e.until!),
        menu: () => untilMenu(
          _e.until,
          onForever: () => setState(() {
            _unfolded = null;
            _e = _e.copyWith(until: null);
          }),
          onPickDay: () => setState(() => _unfolded = _Unfolded.until),
        ),
      ),
      if (_unfolded == _Unfolded.until)
        DayCalendar(
          key: const Key('event-until-calendar'),
          today: state.today,
          due: _e.until,
          onChange: (d) => setState(() {
            _unfolded = null;
            _e = _e.copyWith(until: d);
          }),
        ),
    ],
  ];

  /// The calendar it is in (a menu of the others, and a new one but for a device's event) and its
  /// colour.
  List<Widget> _calendarRows(CalBook state, {required bool onDevice}) {
    final calendar = state.calendarOf(_e.calendar);
    return [
      PickerRow(
        icon: FLucideIcons.calendar,
        label: 'Calendar',
        leading: ColorDot(calendar.color.on(context), size: 8),
        value: calendar.name,
        menu: () => calendarMenu(
          context,
          state.calendarsFor(widget.o?.event),
          _e.calendar,
          (id) => setState(() => _e = _e.copyWith(calendar: id)),
          onNew: onDevice && widget.o != null ? null : () => _newCalendar(state),
        ),
      ),
      if (!onDevice)
        PickerRow(
          icon: AppIcons.color,
          label: 'Color',
          leading: ColorDot((_color?.name ?? calendar.color).on(context), size: 8),
          value: _color?.label ?? 'The calendar’s',
          menu: () => colorMenu(context, calendar.color, _color, (c) => setState(() => _color = c)),
        ),
    ];
  }

  /// A new calendar (a folder in `Events/`), the event in it.
  Future<void> _newCalendar(CalBook state) async {
    final name = await askName(context, title: 'New Calendar');
    if (name == null) return;
    final id = await state.createCalendar(name);
    if (id != null && mounted) setState(() => _e = _e.copyWith(calendar: id));
  }
}
