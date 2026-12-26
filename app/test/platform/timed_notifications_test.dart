// Linux's notifications (internal 1336): the app shows each at its time while it runs.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/platform/timed_notifications.dart';

void main() {
  testWidgets('each at its time, the late ones only when not stale, the replaced ones never', (tester) async {
    DateTime now() => tester.binding.clock.now();
    final shown = <String>[];
    final start = now();
    Notice at(Duration after, String title) => Notice(
      id: title.hashCode,
      at: start.add(after),
      level: NoticeLevel.normal,
      title: title,
      body: '',
      payload: title,
    );
    var slept = Duration.zero;
    final notifications = TimedNotifications(
      show: (n) async => shown.add(n.title),
      taps: const Stream.empty(),
      now: () => now().add(slept),
    );
    addTearDown(notifications.dispose);

    await notifications.schedule([
      at(const Duration(minutes: 10), 'ten'),
      at(const Duration(seconds: 30), 'soon'),
      at(const Duration(minutes: -5), 'past'),
    ]);
    await tester.pump(const Duration(seconds: 29));
    expect(shown, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(shown, ['soon']);
    await tester.pump(const Duration(minutes: 10));
    expect(shown, ['soon', 'ten']);

    // Scheduled again: only the new ones.
    shown.clear();
    await notifications.schedule([at(const Duration(minutes: 20), 'old')]);
    await notifications.schedule([
      at(const Duration(minutes: 30), 'slept through'),
      at(const Duration(hours: 5), 'just missed'),
      at(const Duration(hours: 9), 'later'),
    ]);
    // The computer slept for five hours and a bit: its timers stood still.
    slept = const Duration(hours: 5);
    await tester.pump(const Duration(minutes: 1));
    expect(shown, ['just missed']);
  });

  test('a text with marks shows as written on a desktop that reads them', () {
    expect(plainForMarkup('R&D: 2 < 3 <b>'), 'R&amp;D: 2 &lt; 3 &lt;b&gt;');
  });
}
