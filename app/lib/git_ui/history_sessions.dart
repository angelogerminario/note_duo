import 'package:sync/sync.dart';

/// Saves of a note close together: a new session starts after 15 minutes without one. [versions]
/// newest first.
final class HistorySession {
  HistorySession(this.versions);

  final List<FileVersion> versions;

  FileVersion get latest => versions.first;
  DateTime get start => versions.last.commit.date;
  DateTime get end => versions.first.commit.date;

  /// The devices (or authors) that saved in it, sorted.
  String get devices =>
      ({for (final v in versions) v.commit.device ?? v.commit.authorName}.toList()..sort()).join(', ');
}

const _gap = Duration(minutes: 15);

/// [versions] (newest first) as sessions, grouped by the local day they ended, newest first.
List<(DateTime day, List<HistorySession> sessions)> historyByDay(List<FileVersion> versions) {
  final sessions = <HistorySession>[];
  for (final version in versions) {
    final last = sessions.lastOrNull?.versions.last;
    if (last != null && last.commit.date.difference(version.commit.date) < _gap) {
      sessions.last.versions.add(version);
    } else {
      sessions.add(HistorySession([version]));
    }
  }
  final days = <DateTime, List<HistorySession>>{};
  for (final session in sessions) {
    final end = session.end.toLocal();
    days.putIfAbsent(DateTime(end.year, end.month, end.day), () => []).add(session);
  }
  final sorted = days.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final day in sorted) (day, days[day]!..sort((a, b) => b.end.compareTo(a.end)))];
}
