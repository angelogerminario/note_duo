import 'package:flutter/scheduler.dart';

/// Runs [action] now, or right after the frame when called while one is built, laid out or
/// painted: a scroll's notices can come during layout (its content changed under a fling or
/// a spring back), when state and providers may not change.
void outsideFrame(VoidCallback action) {
  final binding = SchedulerBinding.instance;
  if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
    binding.addPostFrameCallback((_) => action());
  } else {
    action();
  }
}
