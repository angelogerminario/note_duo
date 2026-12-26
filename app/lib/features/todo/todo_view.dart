import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart';

/// What the To-do screen shows: Upcoming ([upcomingView]) or a list, by its title; the one last open on this device at
/// launch.
final todoViewProvider = NotifierProvider<TodoViewNow, String>(TodoViewNow.new);

class TodoViewNow extends Notifier<String> {
  @override
  String build() => ref.read(todoViewPreference.provider) ?? upcomingView;

  void show(String view) {
    if (view == state) return;
    state = view;
    unawaited(ref.read(plannerSettingsProvider).setTodoView(view));
  }
}

/// The list [view] names in [file]; null: Upcoming, or a list no longer there.
int? shownList(TodoFile file, String view) {
  if (view == upcomingView) return null;
  final i = file.lists.indexWhere((l) => l.title == view);
  return i < 0 ? null : i;
}
