import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cal_state.dart';
import 'calendar_data.dart';
import 'common.dart';
import 'side_sections.dart';

/// The Calendar screen's part of the app's sidebar, under the vault: search, then on a phone the
/// views and the calendars, with room Today, To-dos and Calendars. [onPicked]: a view or a day
/// picked (a phone's sidebar makes way).
class CalendarSide extends ConsumerWidget {
  const CalendarSide({super.key, this.onPicked, this.end = 0});

  final VoidCallback? onPicked;

  /// Room after the last row (the sidebar's corner).
  final double end;

  @override
  Widget build(BuildContext context, WidgetRef ref) => CalScope(
    state: ref.watch(calStateProvider),
    child: KeyedSubtree(
      key: const Key('calendar-side'),
      child: isPhone(context)
          ? PhoneSections(onPicked: onPicked, end: end)
          : WideSections(onPicked: onPicked, end: end),
    ),
  );
}
