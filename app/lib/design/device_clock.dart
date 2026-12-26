import 'package:flutter/widgets.dart';

import 'relative_time.dart';

/// [time] as the device's clock shows it, where there is no context (a notification's words).
String deviceClock(DateTime time) =>
    clockTime(time, use24Hour: WidgetsBinding.instance.platformDispatcher.alwaysUse24HourFormat);

/// Hours as the device's clock shows them: the one place the calendar, the to-dos and their
/// settings ask (a time field follows the device by itself, its `hour24` left out).
extension DeviceClock on BuildContext {
  /// Whether the device is on 24-hour time.
  bool get use24Hour => MediaQuery.alwaysUse24HourFormatOf(this);

  /// "14:05", or "2:05 PM".
  String clock(DateTime time) => clockTime(time, use24Hour: use24Hour);

  /// A whole hour beside a day's hours: "14:00", or "2 PM".
  String hour(int hour) => use24Hour
      ? clockTime(DateTime(2000, 1, 1, hour))
      : '${hour % 12 == 0 ? 12 : hour % 12} ${hour < 12 ? 'AM' : 'PM'}';
}
