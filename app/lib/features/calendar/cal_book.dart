import 'dart:async';

import 'package:duo_ui/duo_ui.dart' show FLucideIcons;
import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/app_icons.dart';
import '../../planner_data/planner_data.dart';
import 'cal_calendars.dart';
import 'cal_model.dart';
import 'cal_queue.dart';
import 'cal_types.dart';

/// What the calendar holds, as last read: events, to-dos, calendars, holidays, what is hidden; and
/// the writes that change it. What shows of it (the day, the view) is `CalState`'s: a widget that needs
/// only this asks for it (`CalScope.book`), and a day picked leaves it alone.
abstract class CalBook extends ChangeNotifier {
  CalBook(CalData data, {this.onSaveFailed}) {
    _derive(data);
  }

  /// Told what the vault didn't take, once for each change.
  final SaveFailed? onSaveFailed;

  /// The data changed (this object's own listeners hear of the view too).
  Listenable get dataChanges => _dataChanges;
  final _dataChanges = _Bell();

  late CalData _data;
  DateTime get today => _data.today;
  DateTime get now => _data.clock();

  /// The events (the vault's notes, then the subscriptions') as read; changed ones in place
  /// until they are read again.
  late List<CalEvent> events;

  /// The to-dos of `To-do.md`, every list's.
  late List<Task> tasks;
  late Map<String, Calendar> calendars;
  late List<CalGroup> groups;

  /// The device's accounts, each a group of its calendars (internal 1111).
  late List<({String id, CalGroup group})> accounts;

  /// The CalDAV accounts on this device, each a group of its calendars (internal 1128).
  late List<({String id, CalGroup group})> calDavAccounts;

  /// The calendars (and to-do lists, the holidays) hidden on this device.
  Set<String> hidden = const {};

  /// The countries whose holidays show, in their order.
  List<HolidayPick> get holidayPicks => _data.holidayPicks;

  /// Where the hidden calendars and the holidays are kept; null in tests without a device.
  PlannerSettings? get settings => _data.settings;

  /// Whether the vault can be written (else the calendar only shows).
  bool get canEdit => _data.eventWrites != null;
  bool get canEditTasks => _data.todoEdits?.canEdit ?? false;

  /// New data from the app's providers.
  void take(CalData data) => _set(() => _derive(data));

  void _derive(CalData data) {
    _data = data;
    events = data.feeds.isEmpty && data.device.events.isEmpty && data.calDav.isEmpty
        ? data.events
        : [
            ...data.events,
            for (final f in data.feeds) ...f.feed.events,
            ...data.device.events,
            for (final a in data.calDav.values) ...a.events,
          ];
    final todos = data.todos;
    tasks = [
      if (todos != null)
        for (final t in todos.all) Task(t, listTitle: todos.lists[t.list].title),
    ];
    final lists = [
      for (final l in todos?.lists ?? const <TodoList>[])
        Calendar(id: taskListId(l.title), name: l.title, color: todoListColor, kind: CalendarKind.tasks),
    ];
    final holidays = [
      for (final (i, h) in data.holidays.indexed)
        Calendar(
          id: h.id,
          name: h.name,
          color: h.pick.color ?? holidayColorAt(i),
          kind: CalendarKind.holidays,
        ),
    ];
    final subscribed = [
      for (final f in data.feeds)
        Calendar(id: f.sub.calendarId, name: f.sub.name, color: f.sub.color, kind: CalendarKind.subscription),
    ];
    groups = [
      (name: 'Calendars', icon: FLucideIcons.calendarDays, calendars: data.calendars),
      (name: 'To-do lists', icon: FLucideIcons.listChecks, calendars: lists),
      (name: 'Holidays', icon: AppIcons.flag, calendars: holidays),
      (name: 'Subscriptions', icon: FLucideIcons.rss, calendars: subscribed),
    ];
    accounts = deviceGroups(data.device);
    calDavAccounts = calDavGroups(data.calDavAccounts, data.calDav);
    calendars = {
      for (final g in [
        ...groups,
        for (final a in [...accounts, ...calDavAccounts]) a.group,
      ])
        for (final c in g.calendars) c.id: c,
    };
    hidden = data.hidden;
    _onCache.clear();
    _holidayEvents.clear();
  }

  // What shows.

  Iterable<CalEvent> get shownEvents => events.where((e) => !hidden.contains(e.calendar));
  Iterable<Task> get shownTasks => tasks.where((t) => !hidden.contains(t.list));

  List<CalEvent>? _byIdFrom;
  late Map<String, CalEvent> _byId;
  Map<String, CalEvent> get byId {
    if (!identical(_byIdFrom, events)) {
      _byIdFrom = events;
      _byId = {for (final e in events) e.id: e};
    }
    return _byId;
  }

  final _onCache = <DateTime, List<Occurrence>>{};
  final _holidayEvents = <DateTime, List<CalEvent>>{};

  /// [d]'s events (the holidays first, then all-day ones, then by start), kept until the data
  /// changes.
  List<Occurrence> on(DateTime d) {
    final key = dayOnly(d);
    return _onCache.putIfAbsent(key, () {
      final found = occurrencesOn(shownEvents, key);
      found.insertAll(0, [
        for (final h in _holidayEvents.putIfAbsent(key, () => _holidaysOn(key)))
          if (!hidden.contains(h.calendar)) Occurrence(h, key, key),
      ]);
      return found;
    });
  }

  /// [day]'s holidays, each an all-day event of its country's calendar (read-only).
  List<CalEvent> _holidaysOn(DateTime day) => [
    for (final c in _data.holidays)
      if (c.holidays.on(day) case final h?) holidayEvent(c.id, h),
  ];

  /// The to-dos [d] shows: today the open ones due then or before, and those ticked today; a
  /// day to come its open ones; a day gone those ticked on it.
  List<Task> tasksDue(DateTime d) {
    final byTodo = {for (final t in shownTasks) t.todo: t};
    return [for (final t in todosOn(byTodo.keys, d, today)) byTodo[t]!];
  }

  Calendar calendarOf(String id) => calendars[id] ?? calendarById(id);

  /// Subscribed calendar [id]'s subscription and feed; null for another calendar.
  ({Subscription sub, Feed feed})? feedOf(String id) =>
      _data.feeds.where((f) => f.sub.calendarId == id).firstOrNull;

  /// Subscribing and changing the subscriptions; null without a vault.
  SubscriptionEdits? get subscriptionEdits => _data.subscriptionEdits;

  /// Whether the app may read the device's calendars, and asking for it.
  (CalendarAccess, DeviceEvents?) get device => (_data.device.access, _data.deviceEvents);

  /// Device event [id]'s time on the device (its event, series, place in it); null for another.
  DeviceEvent? deviceTime(String id) => _data.device.times[id];

  /// What the device's calendars didn't take, for a toast (`DeviceProblems`).
  final problem = ValueNotifier<String?>(null);

  /// The device or CalDAV account calendar [id] is in (its name); null for another calendar.
  String? accountOf(String id) => [
    ...accounts,
    ...calDavAccounts,
  ].where((a) => a.group.calendars.any((c) => c.id == id)).firstOrNull?.group.name;

  /// The CalDAV accounts (adding, removing), their sync and writes; null in tests without them.
  CalDavAccounts? get calDavAccountEdits => _data.calDavAccountEdits;
  CalDavSync? get calDavSync => _data.calDavSync;

  /// CalDAV account [id]'s calendars as last synced (when, what went wrong).
  CalDavAccountData? calDavData(String id) => _data.calDav[id];

  /// CalDAV account [id] as kept on this device.
  CalDavAccount? calDavAccount(String id) => _data.calDavAccounts.where((a) => a.id == id).firstOrNull;

  /// [e]'s colour: its own, its series', else its calendar's.
  String colorOfEvent(CalEvent e) => colorOf(e, byId, {for (final c in calendars.values) c.id: c.color});

  /// The calendars that take new events, and the to-do lists.
  /// A vault without calendar folders: "Calendar", made with its first event.
  List<Calendar> get eventCalendars {
    final found = [
      for (final c in calendars.values)
        if (c.kind == CalendarKind.events) c,
    ];
    return found.isEmpty ? [_firstCalendar] : found;
  }

  static final _firstCalendar = Calendar(
    id: calendarFolder('Calendar'),
    name: 'Calendar',
    color: defaultEventColor,
  );
  List<Calendar> get taskLists => [
    for (final c in calendars.values)
      if (c.isTasks) c,
  ];

  // Showing and hiding (on this device); the calendars' own changes are in `cal_manage.dart`.

  /// The calendars hidden made [now], kept on this device.
  void setHidden(Set<String> now) {
    _set(() {
      hidden = now;
      _onCache.clear();
    });
    final settings = _data.settings;
    if (settings == null) return;
    unawaited(
      settings.setHiddenCalendars({
        for (final id in now)
          if (taskListTitle(id) == null) id,
      }),
    );
    unawaited(settings.setHiddenTodoLists({for (final id in now) ?taskListTitle(id)}));
  }

  /// [c] shown as it is now (a colour or a name changed), until the calendars are read again.
  void showCalendar(Calendar c) => _set(() {
    calendars = {...calendars, c.id: c};
    _onCache.clear();
  });

  // Events: written to their notes; shown changed at once, until the notes are read again, or as
  // the notes have them again when a write fails.

  late final _queue = EventQueue(refused: _asRead, failed: onSaveFailed);

  /// [write] after the writes before it ([EventQueue.add]); null too when the vault can't be written.
  Future<T?> queueWrite<T>(Future<T> Function(EventWrites writes) write, {String? what, String? of}) {
    final writes = _data.eventWrites;
    return writes == null ? Future.value() : _queue.add(() => write(writes), what: what, of: of);
  }

  void _asRead() {
    if (!_disposed) take(_data);
  }

  // For the writes (cal_writes.dart).

  /// The events shown as [now] until the notes are read again (a write's change at once).
  void showEvents(List<CalEvent> now) => _set(() {
    events = now;
    _onCache.clear();
  });

  /// How the calendars notify on this device (`event_alerts.dart`).
  ({Map<String, Urgency> levels, int? reminder}) get alerts => _data.alerts;

  /// Writes to the vault's event notes, null when it can't be written.
  EventWrites? get eventWrites => _data.eventWrites;

  /// Writes to To-do.md, null when it can't be written; the note as last read.
  TodoEdits? get todoEdits => _data.todoEdits;
  TodoFile? get todoFile => _data.todos;

  /// Search: the events (each once: its next time from today, else its last) and to-dos whose
  /// words have [query].
  ({List<Occurrence> events, List<Task> tasks}) search(String query) {
    final byTodo = {for (final t in shownTasks) t.todo: t};
    final found = searchPlanner(query, shownEvents, byTodo.keys, today);
    return (events: found.events, tasks: [for (final t in found.todos) byTodo[t]!]);
  }

  void _set(VoidCallback change) {
    change();
    _dataChanges.ring();
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    problem.dispose();
    _dataChanges.dispose();
    super.dispose();
  }
}

class _Bell extends ChangeNotifier {
  void ring() => notifyListeners();
}
