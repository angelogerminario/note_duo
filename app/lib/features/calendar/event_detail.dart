import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show OnFirstLine, shortLink;
import '../../platform/link_opener.dart';
import '../../workspace/workspace.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'caldav_writes.dart';
import 'common.dart';
import 'device_writes.dart';
import 'event_editor.dart';
import 'event_menus.dart';

/// The part of the window a [DetailAnchor] is in: the sidebar's agenda and the month can show
/// the same event, and only the one tapped opens its details.
class DetailPlace extends InheritedWidget {
  const DetailPlace({super.key, required this.name, required super.child});

  final String name;

  static String of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DetailPlace>()?.name ?? 'main';

  @override
  bool updateShouldNotify(DetailPlace oldWidget) => name != oldWidget.name;
}

/// What [CalState.detail] holds while [o]'s details show beside its anchor at [context]: the
/// place, the day it is listed on (an event over days is shown on each) and the time.
String detailKey(BuildContext context, Occurrence o, {DateTime? on}) =>
    '${DetailPlace.of(context)}|${on == null ? '' : dayOnly(on).toIso8601String()}|${o.key}';

/// Shows [o]'s details: beside it with room (its [DetailAnchor], listed [on] that day), a sheet
/// on a phone.
void openDetail(BuildContext context, Occurrence o, {DateTime? on}) {
  if (isPhone(context)) {
    openDetailPanel(context, o);
  } else {
    CalScope.read(context).detail.value = detailKey(context, o, on: on);
  }
}

/// [o]'s details in a panel of their own (a sheet on a phone, a window with room): from a
/// notification, with no row on the screen to show them beside.
void openDetailPanel(BuildContext context, Occurrence o) {
  final state = CalScope.read(context);
  openPanel<void>(
    context,
    title: o.event.title,
    (panel) => CalScope(
      state: state,
      child: SingleChildScrollView(
        padding: EdgeInsets.all(context.tokens.padding),
        child: EventDetail(
          o,
          onClose: () => Navigator.of(panel).pop(),
          onEdit: () {
            Navigator.of(panel).pop();
            openEventEditor(context, o: o);
          },
        ),
      ),
    ),
  );
}

/// [child] with [o]'s details in forui's popover beside it, shown while [CalState.detail]
/// names it (a tap on [child] opens it with [openDetail]; a tap elsewhere closes it).
class DetailAnchor extends StatefulWidget {
  const DetailAnchor({super.key, required this.o, this.on, required this.child});

  final Occurrence o;

  /// The day it is listed on, when an event over days is shown on each.
  final DateTime? on;
  final Widget child;

  @override
  State<DetailAnchor> createState() => _DetailAnchorState();
}

class _DetailAnchorState extends State<DetailAnchor> {
  late CalState _state;
  late String _key;

  /// One function for good, not a new one a build: as New's (`NewBeside`), else details closed while
  /// the calendar is redrawn stay there, unseen but in the way of taps.
  void _change(bool show) {
    if (!show && _state.detail.value == _key) _state.detail.value = null;
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o, state = _state = CalScope.read(context);
    final key = _key = detailKey(context, o, on: widget.on);
    return ValueListenableBuilder(
      valueListenable: state.detail,
      builder: (context, shown, child) => FPopover(
        control: .lifted(shown: shown == key, onChange: _change),
        popoverAnchor: Alignment.topLeft,
        childAnchor: Alignment.topRight,
        constraints: const FPortalConstraints(minWidth: 320, maxWidth: 320),
        popoverBuilder: (_, _) => CalScope(
          state: state,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: EventDetail(
              o,
              onClose: () => state.detail.value = null,
              onEdit: () {
                state.detail.value = null;
                openEventEditor(context, o: o);
              },
            ),
          ),
        ),
        child: child!,
      ),
      child: widget.child,
    );
  }
}

/// An event's details: its name and times, how it repeats, its calendar, place (Directions),
/// call or invitation (Join), reminder and notes; Edit, Delete and its note, or why it can't
/// be changed.
class EventDetail extends ConsumerWidget {
  const EventDetail(this.o, {super.key, required this.onClose, required this.onEdit});

  final Occurrence o;
  final VoidCallback onClose;

  /// Closes the details and opens the editor (from the context that opened them: the
  /// details' own is going).
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = CalScope.book(context);
    final e = state.byId[o.event.id] ?? o.event;
    final series = e.series == null ? null : state.byId[e.series];
    final calendar = state.calendarOf(e.calendar), color = state.colorOfEvent(e).on(context);
    final holiday = calendar.kind == CalendarKind.holidays;
    final subscribed = calendar.kind == CalendarKind.subscription;
    // On the device's calendars or a CalDAV account's: no note of its own.
    final device = calendar.kind == CalendarKind.device || calendar.kind == CalendarKind.caldav;
    final sm = context.text.sm;
    return Column(
      key: const Key('event-detail'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        // A panel says the name in its header, a sheet with the colour before it.
        if (PanelScope.maybeOf(context) != null)
          PanelTitle(e.title, mark: color)
        else
          _title(context, e, color),
        _Line(AppIcons.time, Text(_when(o, e, state.today.year, context.clock), style: sm)),
        if (series ?? (e.repeats ? e : null) case final repeating?)
          _Line(
            AppIcons.repeats,
            Text(
              repeating.repeat.label(repeating.start) +
                  (series != null ? ' (this one changed)' : '') +
                  (repeating.until == null ? '' : ', until ${shortDay(repeating.until!)}'),
              style: sm,
            ),
          ),
        _calendarLine(context, state, calendar, color),
        if (e.location case final place?) _placeLine(context, ref, place),
        if (e.link case final link?) ...[
          FButton(
            key: const Key('join'),
            prefix: Icon(e.meeting == null ? AppIcons.link : AppIcons.meeting),
            onPress: () => _open(ref, link.contains('://') ? link : 'https://$link'),
            child: Text(e.meeting == null ? 'Open the Invitation' : 'Join ${e.meeting}'),
          ),
          Text(shortLink(link), style: context.text.mutedXs, textAlign: TextAlign.center),
        ],
        if (deviceRepeatLabel(state, e) case final words?) _Line(AppIcons.repeats, Text(words, style: sm)),
        if (e.reminder case final r?)
          _Line(
            AppIcons.reminder,
            Text(
              e.allDay && !isDeviceId(e.calendar) ? dayReminderLabel(e.daysBefore) : reminderLabel(r),
              style: sm,
            ),
          ),
        if (e.urgency case final u?)
          _Line(AppIcons.urgency, Text('${u.label}: ${u.detail.toLowerCase()}', style: sm)),
        if (e.notes case final n? when n.isNotEmpty && !holiday) _Line(AppIcons.words, Text(n, style: sm)),
        if (holiday)
          _readOnly(context, e.notes == null ? 'A public holiday.' : 'A public holiday (${e.notes}).')
        else if (subscribed)
          _readOnly(context, 'Read-only. This calendar is a subscription.', id: 'detail-subscribed')
        else if (device && calendar.readOnly)
          _readOnly(
            context,
            'Read-only. This account doesn’t allow changes to this calendar.',
            id: 'detail-device',
          )
        else
          _actions(context, ref, state, e, ownNote: !device),
      ],
    );
  }

  /// Maps by the place's words (Apple's: the iPhone's Maps, a browser elsewhere); a call or an
  /// invitation in its own app.
  static void _open(WidgetRef ref, String link) {
    if (Uri.tryParse(link) case final uri?) unawaited(ref.read(linkOpenerProvider)(uri));
  }

  /// The calendar's colour as a bar, the name, and a round ×: beside the event.
  Widget _title(BuildContext context, CalEvent e, Color color) => Row(
    spacing: 10,
    children: [
      Container(
        width: 4,
        height: 24,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.all(context.tokens.capsule(4))),
      ),
      Expanded(child: Text(e.title, style: context.text.lg.semiBold)),
      RoundButton(
        key: const Key('detail-close'),
        icon: AppIcons.close,
        semanticsLabel: 'Close',
        diameter: 30,
        onPress: onClose,
      ),
    ],
  );

  /// Its calendar: the kind's icon, the colour and the name (with the account's, or what kind of
  /// calendar it is).
  Widget _calendarLine(BuildContext context, CalBook state, Calendar calendar, Color color) {
    final account = calendar.kind == CalendarKind.device || calendar.kind == CalendarKind.caldav
        ? state.accountOf(calendar.id)
        : null;
    final name = switch (calendar.kind) {
      CalendarKind.holidays => 'Holidays · ${calendar.name}',
      CalendarKind.subscription => 'Subscribed · ${calendar.name}',
      _ when account != null => '$account · ${calendar.name}',
      _ => calendar.name,
    };
    return _Line(
      switch (calendar.kind) {
        CalendarKind.holidays => AppIcons.flag,
        CalendarKind.subscription => FLucideIcons.rss,
        CalendarKind.device => FLucideIcons.smartphone,
        CalendarKind.caldav => FLucideIcons.cloud,
        _ => AppIcons.calendar,
      },
      Row(
        spacing: 6,
        children: [
          ColorDot(color, size: 8),
          Flexible(
            child: Text(name, style: context.text.sm, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  /// The place: a tap anywhere on it is the way there.
  Widget _placeLine(BuildContext context, WidgetRef ref, String place) => FTappable(
    key: const Key('directions'),
    semanticsLabel: 'Directions to $place',
    behavior: HitTestBehavior.opaque,
    onPress: () => _open(ref, 'https://maps.apple.com/?q=${Uri.encodeQueryComponent(place)}'),
    child: _Line(
      AppIcons.place,
      Text(place, style: context.text.sm),
      end: Icon(AppIcons.open, size: 18, color: context.theme.colors.primary),
    ),
  );

  /// Why it can't be changed, in place of the buttons.
  Widget _readOnly(BuildContext context, String why, {String? id}) =>
      _Line(AppIcons.encrypted, Text(why, key: id == null ? null : Key(id), style: context.text.mutedSm));

  /// Delete (a red bin), its note ([ownNote]: an event of the vault's calendars) and Edit, as big
  /// as a thumb.
  Widget _actions(BuildContext context, WidgetRef ref, CalBook state, CalEvent e, {required bool ownNote}) {
    final canChange = state.canChange(e);
    Widget words(String text) => Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis));
    return Padding(
      padding: EdgeInsets.only(top: context.tokens.gap / 2),
      child: Row(
        spacing: context.tokens.gap,
        children: [
          if (canChange)
            Builder(
              builder: (context) => DeleteButton(
                key: const Key('detail-delete'),
                onPress: () => _delete(context, state, e),
              ),
            ),
          // Its note, in Notes (the event is a note of its calendar's folder).
          if (ownNote)
            Expanded(
              flex: 4,
              child: FButton(
                key: const Key('detail-note'),
                variant: .outline,
                prefix: const Icon(AppIcons.note),
                onPress: () {
                  onClose();
                  ref.read(workspaceProvider.notifier).open(NoteDestination(VaultPath(e.id)));
                },
                child: words('Open Note'),
              ),
            ),
          if (canChange)
            Expanded(
              flex: 3,
              child: FButton(
                key: const Key('detail-edit'),
                prefix: const Icon(AppIcons.edit),
                onPress: onEdit,
                child: words('Edit'),
              ),
            ),
        ],
      ),
    );
  }

  void _delete(BuildContext context, CalBook state, CalEvent e) {
    if (isDeviceId(e.calendar)) return deleteFromDevice(context, state, e, onClose);
    if (isCalDavId(e.calendar)) return deleteFromCalDav(context, state, o, onClose);
    if (!e.repeats) {
      final notices = Notices.of(context);
      onClose();
      return deleteWithUndo(notices, state, e);
    }
    askWhichToDelete(
      context,
      onOne: () {
        onClose();
        state.deleteEvent(e, only: o.day);
      },
      title: e.title,
      onAll: () {
        onClose();
        state.deleteEvent(e);
      },
    );
  }
}

/// When [o] is: its day or days, with the times unless it is all day.
String _when(Occurrence o, CalEvent e, int year, String Function(DateTime) clock) => e.allDay
    ? (o.overDays ? '${shortDay(o.start)} – ${shortDay(o.end)}' : longDay(o.start, thisYear: year))
    : o.overDays
    ? '${shortDay(o.start)} ${clock(o.start)} – ${shortDay(o.end)} ${clock(o.end)}'
    : '${longDay(o.start, thisYear: year)} · ${clock(o.start)} – ${clock(o.end)}';

/// A line of the details: an icon in the accent in the middle of [child]'s first line, [child], then [end].
class _Line extends StatelessWidget {
  const _Line(this.icon, this.child, {this.end});

  final IconData icon;
  final Widget child;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final style = context.text.sm;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        OnFirstLine(
          style: style,
          child: Icon(icon, size: 18, color: context.theme.colors.primary),
        ),
        Expanded(child: child),
        if (end case final end?) OnFirstLine(style: style, child: end),
      ],
    );
  }
}
