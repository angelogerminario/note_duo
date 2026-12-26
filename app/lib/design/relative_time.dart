/// When [time] was, said in English: "just now", "5 minutes ago", "yesterday", "last week", "3
/// months ago". A time after [now] (another device's clock) is "just now". [short]: "5 min ago".
String relativeTime(DateTime time, DateTime now, {bool short = false}) {
  final d = now.difference(time);
  String ago(int n, String unit, String last) => n == 1 ? last : '$n ${unit}s ago';
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1 && short) return '${d.inMinutes} min ago';
  if (d.inHours < 1) return ago(d.inMinutes, 'minute', '1 minute ago');
  if (d.inDays < 1) return ago(d.inHours, 'hour', '1 hour ago');
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(time.year, time.month, time.day)).inDays;
  if (days < 7) return ago(days, 'day', 'yesterday');
  if (days < 30) return ago(days ~/ 7, 'week', 'last week');
  final months = (now.year - time.year) * 12 + now.month - time.month;
  if (months < 12) return ago(months < 1 ? 1 : months, 'month', 'last month');
  return ago(months ~/ 12, 'year', 'last year');
}

/// [relativeTime] in a word or two, for a small card: "now", "10 min", "3 hours", "Yesterday",
/// "4 days", "2 weeks", "3 months", "1 year".
String shortRelativeTime(DateTime time, DateTime now) {
  final d = now.difference(time);
  String count(int n, String unit) => n == 1 ? '1 $unit' : '$n ${unit}s';
  if (d.inMinutes < 1) return 'now';
  if (d.inHours < 1) return '${d.inMinutes} min';
  if (d.inDays < 1) return count(d.inHours, 'hour');
  final today = DateTime.utc(now.year, now.month, now.day);
  final days = today.difference(DateTime.utc(time.year, time.month, time.day)).inDays;
  if (days <= 1) return 'Yesterday';
  if (days < 7) return count(days, 'day');
  if (days < 30) return count(days ~/ 7, 'week');
  if (days < 365) return count(days ~/ 30, 'month');
  return count(days ~/ 365, 'year');
}

/// English month abbreviations ("Jan" … "Dec").
const monthAbbreviations = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "24 Nov 2026", or without its year when it is [thisYear]: "24 Nov". The day first, as everywhere.
String abbreviatedDate(DateTime d, {int? thisYear}) =>
    '${d.day} ${monthAbbreviations[d.month - 1]}${d.year == thisYear ? '' : ' ${d.year}'}';

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// "Tuesday 24 Nov 2026" (a day's heading).
String dayHeading(DateTime d) => '${_weekdays[d.weekday - 1]} ${abbreviatedDate(d)}';

/// A day's heading in a list of the last ones: "Today", "Yesterday", then [dayHeading].
String recentDayHeading(DateTime day, DateTime now) => switch (_daysAgo(day, now)) {
  0 => 'Today',
  1 => 'Yesterday',
  _ => dayHeading(day),
};

/// "Today, 9:40", "Yesterday, 21:05", "24 Nov 2026, 10:30".
String dayAndTime(DateTime time, DateTime now, {bool use24Hour = true}) {
  final day = switch (_daysAgo(time, now)) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => abbreviatedDate(time),
  };
  return '$day, ${clockTime(time, use24Hour: use24Hour)}';
}

/// Days on the calendar (a day of 23 or 25 hours is one).
int _daysAgo(DateTime d, DateTime now) =>
    DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;

/// "14:05", or "2:05 PM" when the device doesn't use 24-hour time
/// (`MediaQuery.alwaysUse24HourFormatOf`).
String clockTime(DateTime d, {bool use24Hour = true}) {
  final mm = d.minute.toString().padLeft(2, '0');
  if (use24Hour) return '${d.hour.toString().padLeft(2, '0')}:$mm';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:$mm ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// When a row's file changed, short (iOS Notes' list): today its time, then "Yesterday", the
/// weekday within the week, "28 Nov" this year, "28 Nov 2025" before. A time after [now]
/// (another device's clock) is today's.
String listDate(DateTime time, DateTime now, {bool use24Hour = true}) {
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(time.year, time.month, time.day)).inDays;
  if (days <= 0) return clockTime(time, use24Hour: use24Hour);
  if (days == 1) return 'Yesterday';
  if (days < 7) return _weekdays[time.weekday - 1];
  return abbreviatedDate(time, thisYear: now.year);
}

/// A length or a place in one, `m:ss` (or `h:mm:ss`); a negative one as `0:00`.
String clockText(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  final h = s ~/ 3600, m = (s ~/ 60) % 60, sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}
