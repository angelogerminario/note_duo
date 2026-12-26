import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/git_ui/history_sessions.dart';
import 'package:sync/sync.dart';

// Version history grouping.

var _n = 0;
FileVersion version(DateTime at, {String? device = 'iPhone', String author = 'Octo'}) => FileVersion(
  CommitSummary(
    id: GitId((++_n).toRadixString(16).padLeft(40, '0')),
    summary: 's',
    message: 's',
    date: at,
    authorName: author,
    device: device,
    parentCount: 1,
  ),
  GitId('b' * 40),
  'Note.md',
);

void main() {
  test('saves within 15 minutes of each other are one session; a longer gap starts one', () {
    final t = DateTime(2026, 11, 24, 10);
    final days = historyByDay([
      version(t),
      version(t.subtract(const Duration(minutes: 10)), device: 'Mac'),
      version(t.subtract(const Duration(minutes: 24))), // 14 min after the one before: same
      version(t.subtract(const Duration(minutes: 40))), // 16 min: a new one
    ]);
    expect(days, hasLength(1));
    final sessions = days.single.$2;
    expect([for (final s in sessions) s.versions.length], [3, 1]);
    expect(sessions.first.devices, 'Mac, iPhone');
    expect(sessions.first.start, t.subtract(const Duration(minutes: 24)));
    expect(sessions.first.end, t);
  });

  test('grouped by the day they ended, newest day first; a commit without a device shows its author', () {
    final days = historyByDay([
      version(DateTime(2026, 11, 24, 9)),
      version(DateTime(2026, 11, 23, 22), device: null, author: 'Octo Cat'),
    ]);
    expect([for (final (day, _) in days) day], [DateTime(2026, 11, 24), DateTime(2026, 11, 23)]);
    expect(days.last.$2.single.devices, 'Octo Cat');
    expect(historyByDay(const []), isEmpty);
  });
}
