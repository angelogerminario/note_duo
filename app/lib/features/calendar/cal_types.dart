import 'package:flutter/widgets.dart' show IconData;
import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart';
import 'cal_model.dart';

/// The calendar's views. A phone has Schedule (the one it opens on), 3 Days and Month; with room Week (the
/// one it opens on) and Month. No To-dos (internal 1760: the To-do screen has them).
enum CalView {
  schedule('Schedule'),
  threeDays('3 Days'),
  week('Week'),
  month('Month');

  const CalView(this.label);
  final String label;

  static const phone = [schedule, threeDays, month];

  /// With room: Week and Month (Schedule is the sidebar's Today).
  static const wide = [week, month];

  /// This view where [views] are the ones there are.
  CalView within(List<CalView> views) => views.contains(this)
      ? this
      : switch (this) {
          threeDays => week,
          week => threeDays,
          _ => views.first,
        };
}

/// Where the calendar on top rests: the strip of days, or the whole month (Month, the view under
/// it pushed away).
enum Fold { strip, full }

/// A group of the sidebar's calendars: the vault's, To-do.md's lists, the holidays, the
/// subscriptions.
typedef CalGroup = ({String name, IconData icon, List<Calendar> calendars});

/// What the calendar reads (from the app's providers, `calendar_data.dart`) and the writes it
/// can make: null ones in a vault that can't be written.
typedef CalData = ({
  DateTime today,
  List<CalEvent> events,
  List<Calendar> calendars,
  TodoFile? todos,

  /// The holidays of the countries picked, each a calendar (internal 1008).
  List<HolidayCalendar> holidays,

  /// The countries picked, in their order (to change them).
  List<HolidayPick> holidayPicks,

  /// The calendars subscribed to by link, each with its feed as last fetched (internal 1104).
  List<({Subscription sub, Feed feed})> feeds,

  /// Subscribing and changing the subscriptions; null without a vault.
  SubscriptionEdits? subscriptionEdits,

  /// The device's calendars and their events (internal 1111), and asking for them.
  DeviceData device,
  DeviceEvents? deviceEvents,

  /// The CalDAV accounts on this device, their calendars and events (internal 1128); adding and
  /// removing accounts, syncing and writing.
  List<CalDavAccount> calDavAccounts,
  Map<String, CalDavAccountData> calDav,
  CalDavAccounts? calDavAccountEdits,
  CalDavSync? calDavSync,
  Set<String> hidden,
  EventWrites? eventWrites,
  TodoEdits? todoEdits,
  PlannerSettings? settings,

  /// How the calendars notify as picked on this device, by id; the reminder a new event with a
  /// time starts with (internal 1289).
  ({Map<String, Urgency> levels, int? reminder}) alerts,
  DateTime Function() clock,
});
