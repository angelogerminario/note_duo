import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import 'planner_settings.dart';
import 'todo_edits.dart';

// What the to-do pieces both screens show (the To-do screen's, the calendar's: internal 1164)
// read and change.

/// Upcoming's name in the device's preferences ([todoViewPreference]).
const upcomingView = 'upcoming';

/// The to-dos' changes while they can be made: null without a vault, in a read-only one, or
/// while `To-do.md` can't be edited.
TodoEdits? writableTodos(WidgetRef ref) {
  final edits = ref.watch(todoEditsProvider);
  return edits != null && edits.canEdit ? edits : null;
}

/// Whether the done to-dos show (Show Done, on this device).
bool showDone(WidgetRef ref) => ref.watch(showDonePreference.provider);

/// Show Done turned over.
void toggleShowDone(WidgetRef ref) =>
    unawaited(ref.read(plannerSettingsProvider).setShowDone(!ref.read(showDonePreference.provider)));

/// Monday of the week after [today]'s ("Next Week").
DateTime nextWeek(DateTime today) => addDays(today, 8 - today.weekday);
