import 'package:flutter/foundation.dart';
import 'package:planner/planner.dart';

/// Week's day columns with room, which scroll freely without picking a day,
/// and what stands over them: the strip follows where they are, the title names
/// what they show, Today brings today into them. What moves them ([driver]) is Week's own,
/// there while it shows.
class WeekLink {
  /// Days are counted from it.
  static final epoch = DateTime(2000);

  /// The first column's day, in days from [epoch], fractional while the columns move; null with
  /// no Week shown.
  final first = ValueNotifier<double?>(null);

  /// The day mostly in the first column (null with no Week shown).
  final firstDay = ValueNotifier<DateTime?>(null);

  WeekDriver? driver;

  /// Gone with the calendar's state (a Week leaving after it sets nothing).
  bool get disposed => _disposed;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    first.dispose();
    firstDay.dispose();
  }

  /// [day] among the columns.
  bool shows(DateTime day) {
    final f = firstDay.value;
    return f != null && !day.isBefore(f) && day.isBefore(addDays(f, 7));
  }
}

/// What moves Week's columns: a finger's drag (its speed at the end gliding on, to rest on a
/// day's edge), a wheel's or trackpad's, a step of days, a day brought into them.
abstract interface class WeekDriver {
  void dragStart();
  void dragUpdate(double dx);
  void dragEnd(double velocity);
  void wheel(double dx);
  void by(int days);
  void reveal(DateTime day);
}
