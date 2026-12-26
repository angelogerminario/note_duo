import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

/// What time it is now (tests give a fixed time).
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Today (its midnight), moving on at midnight: the to-dos' late ones, the calendar's today.
final todayProvider = NotifierProvider<Today, DateTime>(Today.new);

class Today extends Notifier<DateTime> {
  Timer? _midnight;

  @override
  DateTime build() {
    final now = ref.watch(clockProvider);
    ref.onDispose(() => _midnight?.cancel());
    _wait(now);
    return dayOnly(now());
  }

  /// A timer to the next midnight (a second past it); late when the app was asleep, so the day
  /// moves on as it wakes.
  void _wait(DateTime Function() now) {
    _midnight?.cancel();
    final t = now();
    _midnight = Timer(addDays(dayOnly(t), 1).difference(t) + const Duration(seconds: 1), () {
      state = dayOnly(now());
      _wait(now);
    });
  }
}
