import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_state.dart';
import 'side_section.dart';

/// The sidebar's section that asks for the device's calendars (internal 1112): before the system
/// has asked, a button that asks; after a no, where it is given back (Settings). Nothing once
/// they can be read (each account is then a section of its own) or on a system without them.
class DeviceCalendarsSection extends StatelessWidget {
  const DeviceCalendarsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context);
    final (access, device) = state.device;
    if (device == null) return const SliverToBoxAdapter();
    final (text, button) = switch (access) {
      CalendarAccess.notAsked => (
        'Show calendars from the accounts on this device, such as iCloud, Google or Exchange.',
        (key: 'device-calendars-ask', title: 'Show Calendars', onPress: device.requestAccess),
      ),
      CalendarAccess.denied || CalendarAccess.writeOnly => (
        'Note Duo can’t read this device’s calendars. Allow it in Settings › Note Duo › '
            'Calendars.',
        (key: 'device-calendars-settings', title: 'Open Settings', onPress: device.openSettings),
      ),
      CalendarAccess.restricted => ('Reading calendars is restricted on this device.', null),
      CalendarAccess.granted || CalendarAccess.unavailable => (null, null),
    };
    if (text == null) return const SliverToBoxAdapter();
    final tokens = context.tokens;
    return SideSection(
      id: 'device',
      title: 'Device Calendars',
      icon: FLucideIcons.smartphone,
      // At the calendars' margin, its words as theirs ("None yet") (internal 1166).
      rows: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: tokens.gap / 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SidebarHint(text, key: const Key('device-calendars-text')),
            // Under the words, on their line.
            if (button != null)
              Padding(
                padding: context.theme.sidebarStyle.groupStyle.itemStyle.padding
                    .resolve(Directionality.of(context))
                    .copyWith(top: 0, bottom: 0),
                child: FButton(
                  key: Key(button.key),
                  variant: .outline,
                  size: .sm,
                  onPress: () => unawaited(button.onPress()),
                  child: Text(button.title),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
