import 'package:flutter/widgets.dart';

import '../../platform/system_words.dart';
import 'permission_samples.dart';
import 'setup_page.dart';

// A page before a system's question says what it is for. Its button is Continue, never Allow: the
// answer is the system's to take.

/// Before the system asks whether the app may notify.
class NotificationsAsk extends StatelessWidget {
  const NotificationsAsk({super.key, required this.onContinue, required this.onNotNow});

  final VoidCallback? onContinue, onNotNow;

  @override
  Widget build(BuildContext context) => SetupPage(
    id: 'notifications',
    picture: const NoticesSample(),
    title: 'Notifications',
    detail: 'Note Duo can remind you of events and to-dos.',
    next: ('Continue', onContinue),
    other: ('Not Now', onNotNow),
  );
}

/// Before the system asks for the device's calendars.
class CalendarsAsk extends StatelessWidget {
  const CalendarsAsk({super.key, required this.onContinue, required this.onNotNow});

  final VoidCallback? onContinue, onNotNow;

  @override
  Widget build(BuildContext context) => SetupPage(
    id: 'calendars',
    picture: const CalendarsSample(),
    title: 'Calendars',
    detail:
        'Note Duo can show and change the events of the calendars on this ${SystemWords.here.deviceName}, '
        'such as iCloud or Google.',
    next: ('Continue', onContinue),
    other: ('Not Now', onNotNow),
  );
}
