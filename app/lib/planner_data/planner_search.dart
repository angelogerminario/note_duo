import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../services/services.dart';
import 'alert_taps.dart';
import 'caldav_events.dart';
import 'device_events.dart';
import 'event_notes.dart';
import 'feeds.dart';
import 'planner_settings.dart';
import 'today.dart';
import 'todo_edits.dart';

/// The open to-dos and the events a search looks through: those of the calendars and lists shown on
/// this device, wherever they are kept (the vault, accounts, subscriptions, the device). What is
/// still being read comes in as it is, so listen to it while the search is open.
final plannerSearchProvider = Provider.autoDispose<PlannerSearch>((ref) {
  final hidden = ref.watch(hiddenCalendarsProvider), hiddenLists = ref.watch(hiddenTodoListsProvider);
  return PlannerSearch(
    today: ref.watch(todayProvider),
    events: [
      for (final events in [
        ref.watch(eventNotesProvider).value?.events.values ?? const <CalEvent>[],
        for (final account in ref.watch(calDavProvider).values) account.events,
        for (final feed in ref.watch(feedsProvider).values) feed.events,
        ref.watch(deviceEventsProvider).events,
      ])
        for (final e in events)
          if (!hidden.contains(e.calendar)) e,
    ],
    todos: [
      for (final list in ref.watch(todoFileProvider)?.lists ?? const <TodoList>[])
        if (!hiddenLists.contains(list.title))
          for (final t in list.items)
            if (!t.done) (todo: t, list: list.title),
    ],
  );
});

/// Shows an event's day and the event, or a to-do in its list, on its own screen: as its
/// notification does when tapped.
void showPlanned(WidgetRef ref, AlertKind kind, {required String id, required DateTime day}) {
  final vault = ref.read(openVaultIdProvider);
  if (vault == null) return;
  ref.read(alertTapProvider.notifier).tapped(AlertTap(vault: vault, kind: kind, id: id, day: dayOnly(day)));
}

@immutable
final class PlannerSearch {
  const PlannerSearch({required this.today, required this.events, required this.todos});

  final DateTime today;
  final List<CalEvent> events;
  final List<({Todo todo, String list})> todos;

  /// What has [query] in its words: each event once, at its next time (else its last), and the
  /// open to-dos with their list.
  ({List<Occurrence> events, List<({Todo todo, String list})> todos}) find(String query) {
    final listOf = {for (final t in todos) t.todo: t.list};
    final found = searchPlanner(query, events, listOf.keys, today);
    return (events: found.events, todos: [for (final t in found.todos) (todo: t, list: listOf[t]!)]);
  }
}
