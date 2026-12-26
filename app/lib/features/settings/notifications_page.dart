import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import '../../platform/system_words.dart';
import '../../services/services.dart';

/// Settings › Notifications (internal 1289), this device's own: whether events and to-dos notify,
/// when the day's own come, the reminder new events start with, what the levels are, and what
/// comes next.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  /// From 5:00 to 12:00, every half hour.
  static final _mornings = [for (var m = 5 * 60; m <= 12 * 60; m += 30) m];

  static String _reminder(int? minutes) => minutes == null ? 'None' : reminderLabel(minutes);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(alertsProvider);
    if (!now.available) {
      return const SettingsSection(
        children: [
          SettingsText(
            key: Key('notify-unavailable'),
            icon: FLucideIcons.bellOff,
            text: 'Not supported on this system',
            detail: 'This system can’t schedule notifications.',
          ),
        ],
      );
    }
    final on = ref.watch(notifyPreference.provider), today = ref.watch(todayProvider);
    final morning = ref.watch(notifyMorningPreference.provider);
    void set<T>(Preference<T> preference, T value) =>
        unawaited(ref.read(devicePreferencesProvider.notifier).set(preference, value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 3,
      children: [
        SettingsSection(
          footer: SystemWords.here.notifiesWhenClosed
              ? 'For events and to-dos in the open vault, even when Note Duo is closed.'
              : 'For events and to-dos in the open vault, only while Note Duo is open.',
          children: [
            SettingsSwitch(
              switchKey: const Key('notify-on'),
              icon: AppIcons.reminder,
              title: 'Notifications',
              value: on,
              onChanged: (v) => set(notifyPreference, v),
            ),
            if (on && now.allowed == false)
              SettingsLink(
                key: const Key('notify-allow'),
                icon: FLucideIcons.bellOff,
                title: 'Permission needed',
                value: 'Allow',
                onPressed: () => unawaited(_allow(ref)),
              ),
          ],
        ),
        if (on) ...[
          SettingsSection(
            title: 'When',
            children: [
              SettingsChoice<int>(
                id: 'notify-morning',
                icon: FLucideIcons.sunrise,
                title: 'Morning',
                value: morning,
                values: _mornings.contains(morning) ? _mornings : [morning, ..._mornings],
                label: (m) => context.clock(DateTime(2000, 1, 1, 0, m)),
                itemId: (m) => '$m',
                onChanged: (m) => set(notifyMorningPreference, m),
              ),
              SettingsSwitch(
                switchKey: const Key('notify-summary'),
                icon: FLucideIcons.listTodo,
                title: 'Morning Summary',
                value: ref.watch(notifySummaryPreference.provider),
                onChanged: (v) => set(notifySummaryPreference, v),
              ),
              SettingsChoice<int?>(
                id: 'notify-new-event',
                icon: FLucideIcons.calendarPlus,
                title: 'New Events',
                value: ref.watch(newEventReminderPreference.provider),
                values: const [null, ...reminderChoices],
                label: _reminder,
                itemId: (m) => '${m ?? 'none'}',
                onChanged: (m) => set(newEventReminderPreference, m),
              ),
            ],
          ),
          SettingsSection(
            title: 'Levels',
            footer: 'To change one calendar or list, hold it in the Calendar sidebar.',
            children: [
              for (final (level, icon, who) in const [
                (Urgency.urgent, AppIcons.urgency, 'Events with a time, urgent to-dos'),
                (Urgency.normal, AppIcons.reminder, 'All-day events, flagged to-dos, to-dos with a reminder'),
                (Urgency.quiet, FLucideIcons.bellMinus, 'Holidays, subscriptions, the other to-dos'),
              ])
                SettingsText(icon: icon, text: '${level.label}: ${level.detail.toLowerCase()}', detail: who),
            ],
          ),
          if (now.plan.isNotEmpty)
            SettingsSection(
              title: 'Coming Up',
              children: [
                for (final (i, a) in now.plan.take(3).indexed)
                  SettingsText(
                    key: Key('notify-next-$i'),
                    text: a.title,
                    detail: '${dayWords(a.at, today)} ${context.clock(a.at)} · ${a.urgency.label}',
                    maxLines: 1,
                  ),
              ],
            ),
        ],
      ],
    );
  }

  /// The system's question the first time, its settings after that (it asks only once).
  static Future<void> _allow(WidgetRef ref) async {
    final alerts = ref.read(alertsProvider.notifier);
    if (ref.read(notifyAskedPreference.provider)) return alerts.openSettings();
    await ref.read(devicePreferencesProvider.notifier).set(notifyAskedPreference, true);
    await alerts.ask();
  }
}
