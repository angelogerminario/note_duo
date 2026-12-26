/// Made-up To-do and Calendar data around a day, for the app's mock vault and the tests
/// (nobody's real notes): a `To-do.md` and calendars in `Events/`, their notes in Full
/// Calendar's format.
library;

import 'src/calendars.dart';
import 'src/days.dart';
import 'src/event.dart';
import 'src/event_note.dart';
import 'src/repeat.dart';

/// `To-do.md` around [today]: four lists, some to-dos late, one with more lines.
String mockTodo(DateTime today) {
  String d(int days) => isoDay(addDays(today, days));
  return '## Inbox\n\n'
      '- [ ] Call the bank about the new card 📅 ${d(-2)}\n'
      '- [ ] Book the car’s service 📅 ${d(0)}\n'
      '- [ ] Answer the landlord ⏫ 📅 ${d(0)}\n'
      '- [ ] Find a present for Leo 📅 ${d(4)}\n'
      '- [ ] Look into a standing desk\n'
      '\n\n'
      '## Home\n\n'
      '- [ ] Water the plants 📅 ${d(1)}\n'
      '- [ ] Change the hall light bulb\n'
      '- [ ] Pick up the parcel 📅 ${d(3)}\n'
      '    📍 Post office, Mill Street 4\n'
      '    https://track.example.com/4471\n'
      '    Ticket 4471, ask at the desk\n'
      '- [ ] Fix the bike’s back brake\n'
      '- [x] Take the recycling out ✅ ${d(-1)}\n'
      '\n\n'
      '## Work\n\n'
      '- [ ] Send the slides to the team ⏫ 📅 ${d(1)}\n'
      '- [ ] Review the onboarding draft 📅 ${d(2)}\n'
      '- [ ] Plan next quarter 📅 ${d(9)}\n'
      '- [x] Expense report ✅ ${d(-2)}\n'
      '\n\n'
      '## Groceries\n\n'
      '- [ ] Oat milk\n'
      '- [ ] Lemons\n'
      '- [ ] Coffee beans\n'
      '- [ ] Bread\n';
}

/// The calendars' folders and colours.
const mockCalendars = {
  'Events/Personal': 'blue',
  'Events/Work': 'cyan',
  'Events/Family': 'orange',
  'Events/Home': 'yellow',
  'Events/Travel': 'purple',
};

/// The events around [today]: some repeating (one with a day of its own), this month's and the
/// next ones, some gone by. Their [CalEvent.id]s are empty: [mockPlannerFiles] names them.
List<CalEvent> mockEvents(DateTime today) {
  final mon = mondayOf(today);
  DateTime at(int days, int h, [int m = 0]) => DateTime(today.year, today.month, today.day + days, h, m);
  DateTime monAt(int days, int h, [int m = 0]) => DateTime(mon.year, mon.month, mon.day + days, h, m);
  CalEvent one(
    String calendar,
    String title,
    DateTime start,
    Duration length, {
    Repeat repeat = Repeat.never,
    String? location,
    String? link,
    int? reminder,
    String? color,
    String? notes,
  }) => CalEvent(
    id: '',
    calendar: 'Events/$calendar',
    title: title,
    start: start,
    end: start.add(length),
    repeat: repeat,
    location: location,
    link: link,
    reminder: reminder,
    color: color,
    notes: notes,
  );
  // [to]: the last day; none, one day.
  CalEvent days(String calendar, String title, int from, [int? to, String? location]) => CalEvent(
    id: '',
    calendar: 'Events/$calendar',
    title: title,
    start: addDays(today, from),
    end: addDays(today, to ?? from),
    allDay: true,
    location: location,
  );
  CalEvent yearly(String calendar, String title, DateTime first, Repeat repeat) => CalEvent(
    id: '',
    calendar: 'Events/$calendar',
    title: title,
    start: first,
    end: first,
    allDay: true,
    repeat: repeat,
    reminder: 1440,
  );
  const h = Duration(hours: 1), half = Duration(minutes: 30);
  final gym = one('Personal', 'Gym', monAt(-56, 18), h, location: 'FitLab');
  return [
    // Repeating.
    one(
      'Work',
      'Standup',
      monAt(-56, 9, 30),
      const Duration(minutes: 15),
      repeat: Repeat.weekdays,
      link: 'https://meet.google.com/abc-defg-hij',
      reminder: 5,
    ),
    one(
      'Personal',
      'Italian class',
      monAt(-49 + 1, 18, 30),
      const Duration(minutes: 90),
      repeat: Repeat.weekly,
      location: 'Language school, Mill Street 12',
      reminder: 30,
      color: 'purple',
    ),
    gym.copyWith(repeat: Repeat.custom, days: const {1, 4}),
    one(
      'Work',
      '1:1 with Dana',
      monAt(-60, 11),
      half,
      repeat: Repeat.biweekly,
      link: 'https://zoom.us/j/1234567890',
    ),
    one(
      'Work',
      'Design review',
      monAt(-54, 15),
      h,
      repeat: Repeat.weekly,
      link: 'https://teams.microsoft.com/l/meetup-join/design-review',
    ).copyWith(skipped: {addDays(mon, 2)}),
    yearly('Home', 'Pay the rent', DateTime(today.year, today.month - 3, 1), Repeat.monthly),
    yearly('Family', "Mum's birthday", DateTime(today.year - 1, 12, 5), Repeat.yearly),
    // This week and the next ones.
    one(
      'Personal',
      'Lunch with Sam',
      at(0, 12, 30),
      h,
      location: 'Corner Bistro, Mill Street 18',
      notes: 'Bring the book I borrowed.',
    ),
    one(
      'Personal',
      'Dentist',
      at(1, 10),
      const Duration(minutes: 45),
      location: 'Dental practice',
      reminder: 60,
    ),
    one('Personal', 'Haircut', at(-2, 17), half),
    one('Family', 'Concert', at(3, 21), const Duration(hours: 2), location: 'City Theatre'),
    days('Personal', 'Hike in the hills', 6),
    one('Personal', 'Dinner with Marco', at(7, 20), const Duration(hours: 2)),
    days('Work', 'Quarter planning', 8),
    one('Travel', 'Flight to Lisbon', at(10, 7, 15), const Duration(minutes: 165), location: 'City Airport'),
    days('Travel', 'Lisbon', 10, 14, 'Lisbon, Portugal'),
    one('Personal', 'Coffee with Giulia', at(15, 16), half, location: 'Corner Café'),
    one(
      'Work',
      'Pitch to the client',
      at(17, 10),
      const Duration(minutes: 90),
      link: 'https://meet.google.com/xyz-abcd-efg',
      reminder: 15,
    ),
    days('Family', "Parents' visit", 20, 21),
    one('Family', 'Christmas dinner', DateTime(today.year, 12, 24, 20), const Duration(hours: 3)),
    one('Personal', "New Year's party", DateTime(today.year, 12, 31, 22), const Duration(hours: 4)),
    one('Home', 'Plumber', at(4, 8, 30), h),
    one('Personal', 'Pottery workshop', at(12, 10), const Duration(hours: 3)),
    // Gone by.
    one('Personal', 'Movie night', at(-5, 21), const Duration(hours: 2)),
    one('Personal', 'Doctor', at(-10, 9, 15), half, location: 'Health centre'),
    days('Work', 'Conference', -21, -20, 'Berlin'),
    days('Family', 'Wedding', -30),
    one('Home', 'Vet', at(-12, 17, 30), half),
  ];
}

/// The files: `To-do.md`, each calendar's folder look, each event's note (path → text).
Map<String, String> mockPlannerFiles(DateTime today) {
  final files = <String, String>{'To-do.md': mockTodo(today)};
  for (final MapEntry(key: folder, value: color) in mockCalendars.entries) {
    files['$folder/.noteduo-folder.json'] = '{\n  "color" : "$color",\n  "version" : 1\n}\n';
  }
  final named = <String, CalEvent>{};
  for (final e in mockEvents(today)) {
    final path = eventPath(e, files.keys.toSet());
    files[path] = eventNote(e);
    named[e.title] = e.copyWith(id: path);
  }
  // Design review's Wednesday this week, moved on its own: a note of its own naming the series.
  if (named['Design review'] case final series?) {
    final day = series.skipped.first;
    final moved = series
        .detached(day)
        .copyWith(
          start: DateTime(day.year, day.month, day.day, 16),
          end: DateTime(day.year, day.month, day.day, 17),
        );
    files[eventPath(moved, files.keys.toSet())] = eventNote(moved);
  }
  return files;
}
