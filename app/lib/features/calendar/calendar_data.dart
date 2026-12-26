import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart';
import '../../services/services.dart';
import 'cal_model.dart';
import 'cal_state.dart';

/// The calendar screen's state ([CalState]), shared by its page and its part of the sidebar,
/// fed from the app's data: the vault's events and calendars, To-do.md, the holidays of the
/// countries picked, the calendars subscribed to (internal 1104), the device's and the CalDAV
/// accounts' (internal 1111, 1128), what is hidden on this device,
/// today; with the writes the vault allows. Kept while the screen is (the screens stay alive
/// offstage).
final calStateProvider = Provider.autoDispose<CalState>((ref) {
  EventNotes? notesFrom;
  var events = const <CalEvent>[];
  List<CalEvent> eventsOf(EventNotes notes) {
    if (!identical(notes, notesFrom)) {
      notesFrom = notes;
      events = notes.events.values.toList();
    }
    return events;
  }

  // The feeds as last paired, so a change elsewhere reads the same list (its events too).
  SubscriptionsFile? subsFrom;
  Map<String, Feed>? feedsFrom;
  var feeds = const <({Subscription sub, Feed feed})>[];
  List<({Subscription sub, Feed feed})> feedsOf(SubscriptionsFile? subs, Map<String, Feed> byId) {
    if (!identical(subs, subsFrom) || !identical(byId, feedsFrom)) {
      (subsFrom, feedsFrom) = (subs, byId);
      feeds = [
        for (final s in subs?.list ?? const <Subscription>[])
          (sub: s, feed: byId[s.id] ?? const Feed(loading: true)),
      ];
    }
    return feeds;
  }

  CalData read() {
    final todos = ref.read(todoEditsProvider);
    return (
      today: ref.read(todayProvider),
      events: eventsOf(ref.read(eventNotesProvider).value ?? EventNotes.empty),
      calendars: [
        for (final c in ref.read(calendarsProvider))
          Calendar(id: c.id, name: c.name, color: c.color ?? defaultEventColor),
      ],
      todos: ref.read(todoFileProvider),
      holidays: ref.read(holidaysProvider).value ?? const [],
      holidayPicks: ref.read(holidayPicksProvider),
      feeds: feedsOf(ref.read(subscriptionsProvider).value, ref.read(feedsProvider)),
      subscriptionEdits: ref.read(subscriptionEditsProvider),
      device: ref.read(deviceEventsProvider),
      deviceEvents: ref.read(deviceEventsProvider.notifier),
      calDavAccounts: ref.read(calDavAccountsProvider).value ?? const [],
      calDav: ref.read(calDavProvider),
      calDavAccountEdits: ref.read(calDavAccountsProvider.notifier),
      calDavSync: ref.read(calDavProvider.notifier),
      hidden: {
        ...ref.read(hiddenCalendarsProvider),
        for (final t in ref.read(hiddenTodoListsProvider)) taskListId(t),
      },
      eventWrites: ref.read(eventWritesProvider),
      todoEdits: todos != null && todos.canEdit ? todos : null,
      settings: ref.read(plannerSettingsProvider),
      alerts: (
        levels: ref.read(calendarAlertsProvider),
        reminder: ref.read(newEventReminderPreference.provider),
      ),
      clock: ref.read(clockProvider),
    );
  }

  CalState? state;
  void again() => state?.take(read());
  // Listened to (not read): they stay alive while the calendar is, and each change comes in.
  ref
    ..listen(todayProvider, (_, _) => again())
    ..listen(eventNotesProvider, (_, _) => again())
    ..listen(calendarsProvider, (_, _) => again())
    ..listen(todoFileProvider, (_, _) => again())
    ..listen(holidaysProvider, (_, _) => again())
    ..listen(holidayPicksProvider, (_, _) => again())
    ..listen(subscriptionsProvider, (_, _) => again())
    ..listen(feedsProvider, (_, _) => again())
    ..listen(subscriptionEditsProvider, (_, _) => again())
    ..listen(deviceEventsProvider, (_, _) => again())
    ..listen(calDavAccountsProvider, (_, _) => again())
    ..listen(calDavProvider, (_, _) => again())
    ..listen(hiddenCalendarsProvider, (_, _) => again())
    ..listen(hiddenTodoListsProvider, (_, _) => again())
    ..listen(eventWritesProvider, (_, _) => again())
    ..listen(todoEditsProvider, (_, _) => again())
    ..listen(plannerSettingsProvider, (_, _) => again())
    ..listen(calendarAlertsProvider, (_, _) => again())
    ..listen(newEventReminderPreference.provider, (_, _) => again());
  final made = state = CalState(
    read(),
    views: ref.read(calendarViewPreference.provider),
    onSaveFailed: ref.read(saveProblemsProvider.notifier).report,
  );
  ref.onDispose(made.dispose);
  return made;
});
