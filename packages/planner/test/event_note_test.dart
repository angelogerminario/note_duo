// Event notes in Full Calendar's "Full Note" format (FILE_FORMATS.md "Events"): read
// leniently, written as the plugin writes them, edited key by key with every other byte kept.
import 'package:planner/planner.dart';
import 'package:test/test.dart';

void main() {
  CalEvent? read(String text, [String path = 'Events/Personal/2026-11-28 Dentist.md']) =>
      readEvent(text, path: path, calendar: calendarOf(path) ?? 'Events');

  test("the format's example", () {
    final e = read(
      '---\ntitle: Dentist\nallDay: false\ntype: single\ndate: 2026-11-28\nstartTime: 09:30\n'
      'endTime: 10:15\nlocation: Mill Street 12, Springfield\nreminder: 30\n---\n\nBring the X-rays.\n',
    )!;
    expect((e.title, e.allDay, e.repeat), ('Dentist', false, Repeat.never));
    expect((e.start, e.end), (DateTime(2026, 11, 28, 9, 30), DateTime(2026, 11, 28, 10, 15)));
    expect((e.location, e.reminder, e.notes), ('Mill Street 12, Springfield', 30, 'Bring the X-rays.'));
    expect(
      (e.id, e.calendar, e.type),
      ('Events/Personal/2026-11-28 Dentist.md', 'Events/Personal', 'single'),
    );
  });

  test("an event's own name out of its note's; other notes have none", () {
    expect(eventNameOf('Events/Family/(Every year on 5 December) Mum’s birthday.md'), 'Mum’s birthday');
    expect(eventNameOf('Events/Personal/2026-11-28 Dentist.md'), 'Dentist');
    expect(eventNameOf('Events/Gym (new).md'), 'Gym (new)');
    expect(eventNameOf('Events/Work/2026-11-28.md'), '2026-11-28', reason: 'nothing but the day');
    expect(eventNameOf('Projects/2026-11-28 Dentist.md'), isNull);
  });

  test('a new note is written in the same order', () {
    final e = CalEvent(
      id: '',
      calendar: 'Events/Personal',
      title: 'Dentist',
      start: DateTime(2026, 11, 28, 9, 30),
      end: DateTime(2026, 11, 28, 10, 15),
      location: 'Mill Street 12, Springfield',
      reminder: 30,
      notes: 'Bring the X-rays.',
    );
    expect(
      eventNote(e),
      '---\ntitle: Dentist\nallDay: false\ntype: single\ndate: 2026-11-28\nstartTime: 09:30\n'
      'endTime: 10:15\nlocation: Mill Street 12, Springfield\nreminder: 30\n---\n\nBring the X-rays.\n',
    );
    expect(eventPath(e, {}), 'Events/Personal/2026-11-28 Dentist.md');
    expect(
      eventPath(e, {'Events/Personal/2026-11-28 dentist.md'}),
      'Events/Personal/2026-11-28 Dentist 2.md',
    );
    // Its own path is free (a note renamed to the name it has).
    expect(
      eventPath(e.copyWith(id: 'Events/Personal/2026-11-28 Dentist.md'), {
        'Events/Personal/2026-11-28 Dentist.md',
      }),
      'Events/Personal/2026-11-28 Dentist.md',
    );
    // A long title is cut, never half an emoji.
    final long = eventNoteName(e.copyWith(title: '${'a' * 108}😀 and more words'));
    expect(long.length, 119);
    expect(long.endsWith('a'), isTrue);
  });

  test("all day, the end is the day after the last (FullCalendar's exclusive end)", () {
    final trip = read('---\ntitle: Lisbon\nallDay: true\ndate: 2026-12-01\nendDate: 2026-12-04\n---\n')!;
    expect((trip.allDay, trip.start, trip.end), (true, DateTime(2026, 12, 1), DateTime(2026, 12, 3)));
    expect(
      eventNote(trip),
      '---\ntitle: Lisbon\nallDay: true\ntype: single\ndate: 2026-12-01\nendDate: 2026-12-04\n---\n',
    );
    final one = read('---\ntitle: Wedding\nallDay: true\ndate: 2026-12-01\nendDate: null\n---\n')!;
    expect(one.end, DateTime(2026, 12, 1));
    expect(eventProperties(one)['endDate'], isNull);
  });

  test('timed over midnight: endDate the day of the end; without it, the next day', () {
    final late = read(
      '---\ntitle: Party\ndate: 2026-12-31\nstartTime: 22:00\nendDate: 2027-01-01\nendTime: 01:30\n---\n',
    )!;
    expect((late.allDay, late.end), (false, DateTime(2027, 1, 1, 1, 30)));
    expect(eventProperties(late)['endDate'], '2027-01-01');
    final bare = read('---\ntitle: Party\ndate: 2026-12-31\nstartTime: 22:00\nendTime: 01:30\n---\n')!;
    expect(bare.end, DateTime(2027, 1, 1, 1, 30));
    final open = read('---\ntitle: Call\ndate: 2026-12-01\nstartTime: 9:00 am\n---\n')!;
    expect(open.end, DateTime(2026, 12, 1, 10), reason: 'no endTime: an hour');
  });

  test('recurring: the letters, startRecur, endRecur the day after the last', () {
    final gym = read(
      '---\ntitle: Gym\nallDay: false\ntype: recurring\ndaysOfWeek: [M, W]\nstartRecur: 2026-11-01\n'
          'endRecur: 2026-12-01\nstartTime: 18:00\nendTime: 19:00\n---\n',
      'Events/Personal/(Every M,W) Gym.md',
    )!;
    expect((gym.repeat, gym.until), (Repeat.custom, DateTime(2026, 11, 30)));
    expect(gym.days, {1, 3});
    expect(gym.start, DateTime(2026, 11, 2, 18), reason: 'its first day: the first Monday from startRecur');
    expect(gym.on(DateTime(2026, 11, 30)), isNotNull);
    expect(gym.on(DateTime(2026, 12, 2)), isNull);
    expect(eventNoteName(gym), '(Every M,W) Gym');
    final weekly = read(
      '---\ntitle: Class\ntype: recurring\ndaysOfWeek:\n  - T\nstartRecur: 2026-11-02\nstartTime: 18:30\n---\n',
    )!;
    expect((weekly.repeat, weekly.start), (Repeat.weekly, DateTime(2026, 11, 3, 18, 30)));
    final every = read(
      '---\ntitle: Walk\nallDay: true\ntype: recurring\ndaysOfWeek: [U, M, T, W, R, F, S]\n---\n',
    )!;
    expect((every.repeat, every.allDay), (Repeat.daily, true));
  });

  test('rrule: startDate, the rule, skipDates', () {
    final standup = read(
      '---\ntitle: Standup\nallDay: false\ntype: rrule\nstartDate: 2026-11-03\nrrule: FREQ=WEEKLY;INTERVAL=2;BYDAY=TU\n'
      'skipDates: [2026-11-17]\nstartTime: 09:30\nendTime: 09:45\n---\n',
    )!;
    expect(standup.repeat, Repeat.biweekly);
    expect(standup.skipped, {DateTime(2026, 11, 17)});
    expect(standup.on(DateTime(2026, 11, 17)), isNull);
    expect(standup.on(DateTime(2026, 12, 1))?.start, DateTime(2026, 12, 1, 9, 30));
    expect(eventNoteName(standup), '(Every 2 weeks on Tuesday) Standup');
    expect(
      eventNote(standup),
      contains(
        'type: rrule\nstartDate: 2026-11-03\nrrule: FREQ=WEEKLY;INTERVAL=2;BYDAY=TU\nskipDates: [2026-11-17]\n',
      ),
    );
  });

  test('read leniently: no type, no title, no allDay; not an event', () {
    final e = read('---\ndate: 2026-11-28\n---\n', 'Events/Personal/2026-11-28 Haircut.md')!;
    expect((e.title, e.allDay, e.start), ('Haircut', true, DateTime(2026, 11, 28)));
    expect(read('---\ntitle: Ideas\ntags: [x]\n---\n'), isNull);
    expect(read('---\ntitle: Bad\ndate: 2026-02-30\n---\n'), isNull);
    expect(read('No frontmatter at all.'), isNull);
    expect(read('---\ntitle: Odd\ntype: rrule\nstartDate: 2026-11-03\nrrule: FREQ=NEVER\n---\n'), isNull);
  });

  test('titles quoted only when YAML needs it', () {
    expect(['Dentist', 'Dentist: check-up', '#1 fan', '2026', 'true', 'Café', "Mum's day"].map(yamlText), [
      'Dentist',
      '"Dentist: check-up"',
      '"#1 fan"',
      '"2026"',
      '"true"',
      'Café',
      "Mum's day",
    ]);
    final e = read('---\ntitle: "Dentist: check-up"\ndate: 2026-11-28\n---\n')!;
    expect(e.title, 'Dentist: check-up');
    expect(eventNoteName(e), '2026-11-28 Dentist check-up');
  });

  group('edits', () {
    const note =
        '---\n'
        'title: Gym\n'
        'allDay: false\n'
        'type: recurring\n'
        'daysOfWeek: [M]\n'
        'startRecur: 2026-11-02\n'
        'startTime: 18:00\n'
        'endTime: 19:00\n'
        'tags:\n'
        '  - sport\n'
        'mood: "good"   # kept\n'
        '---\n'
        '\n'
        'Leg day.\n';
    const path = 'Events/Personal/(Every M) Gym.md';
    final gym = read(note, path)!;
    String edit(CalEvent after) => applyEdits(note, eventEdits(note, gym, after));

    test('a new title changes its line only', () {
      expect(
        edit(gym.copyWith(title: 'Gym: legs')),
        note.replaceFirst('title: Gym\n', 'title: "Gym: legs"\n'),
      );
    });

    test('a new time, a place added, the notes changed', () {
      final after = gym.copyWith(
        start: DateTime(2026, 11, 2, 19),
        end: DateTime(2026, 11, 2, 20, 30),
        location: 'FitLab',
        notes: 'Arms.',
      );
      expect(
        edit(after),
        note
            .replaceFirst(
              'startTime: 18:00\nendTime: 19:00\n',
              'startTime: 19:00\nendTime: 20:30\nlocation: FitLab\n',
            )
            .replaceFirst('Leg day.', 'Arms.'),
      );
      final back = read(edit(after), path)!;
      expect((back.start, back.end, back.location, back.notes), (after.start, after.end, 'FitLab', 'Arms.'));
    });

    test('nothing changed, nothing written; a key taken out takes its line', () {
      expect(eventEdits(note, gym, gym), isEmpty);
      final withReminder = edit(gym.copyWith(reminder: 15));
      expect(withReminder, contains('endTime: 19:00\nreminder: 15\ntags:\n'));
      final back = read(withReminder, path)!;
      expect(applyEdits(withReminder, eventEdits(withReminder, back, back.copyWith(reminder: null))), note);
    });

    test(
      "a day left out turns recurring into the same rule in rrule; that day's own note names the series",
      () {
        final skipped = gym.skipping(DateTime(2026, 11, 16));
        expect(skipped.noteType, 'rrule');
        expect(
          edit(skipped),
          note.replaceFirst(
            'type: recurring\ndaysOfWeek: [M]\nstartRecur: 2026-11-02\n',
            'type: rrule\nstartDate: 2026-11-02\nrrule: FREQ=WEEKLY;BYDAY=MO\nskipDates: [2026-11-16]\n',
          ),
        );
        final series = read(edit(skipped), path)!;
        expect((series.repeat, series.type), (Repeat.weekly, 'rrule'));
        expect(series.skipped, {DateTime(2026, 11, 16)});
        expect(series.on(DateTime(2026, 11, 16)), isNull);
        expect(series.on(DateTime(2026, 11, 23)), isNotNull);
        expect(eventNoteName(series), '(Every week on Monday) Gym');
        // Its skipDates emptied again, it stays rrule (a note read as rrule keeps its type).
        expect(series.copyWith(skipped: {}).noteType, 'rrule');

        final alone = series
            .detached(DateTime(2026, 11, 16))
            .copyWith(start: DateTime(2026, 11, 16, 20), end: DateTime(2026, 11, 16, 21));
        final text = eventNote(alone);
        expect(text, contains('date: 2026-11-16\nstartTime: 20:00\nendTime: 21:00\n'));
        expect(text, contains('series: "[[Events/Personal/(Every M) Gym]]"\n'));
        expect(text, endsWith('---\n\nLeg day.\n'));
        expect(read(text, 'Events/Personal/2026-11-16 Gym.md')!.series, path);
        expect(
          read('---\ndate: 2026-11-16\nseries: "[[(Every M) Gym]]"\n---\n', 'Events/Personal/x.md')!.series,
          path,
        );
      },
    );
  });

  test("an event's own urgency: read, written after its reminder, taken back", () {
    const text =
        '---\ntitle: Dentist\ndate: 2026-11-28\nstartTime: 09:30\nendTime: 10:15\nreminder: 30\n'
        'seen: yes\n---\n';
    final plain = read(text)!;
    expect(plain.urgency, isNull);
    for (final u in Urgency.values) {
      final written = applyEdits(text, eventEdits(text, plain, plain.copyWith(urgency: u)));
      expect(written, contains('reminder: 30\nurgency: ${u.name}\nseen: yes\n'));
      final again = read(written)!;
      expect(again.urgency, u);
      expect(applyEdits(written, eventEdits(written, again, again.copyWith(urgency: null))), text);
    }
    expect(read(text.replaceFirst('seen: yes', 'urgency: whenever'))!.urgency, isNull);
    expect(plain.copyWith(urgency: Urgency.quiet).detached(plain.start).urgency, Urgency.quiet);
  });

  test('calendars: the folders right in Events, and Events itself', () {
    expect(calendarOf('Events/Work/2026-11-28 Review.md'), 'Events/Work');
    expect(calendarOf('Events/2026-11-28 Review.md'), 'Events');
    expect(calendarOf('Events/Work/Old/2026-11-28 Review.md'), isNull);
    expect(calendarOf('Events/Work/.noteduo-folder.json'), isNull);
    expect(calendarOf('Notes/2026-11-28 Review.md'), isNull);
    expect(const EventCalendar(id: 'Events/Work').name, 'Work');
    expect(calendarFolder('Uni: lessons'), 'Events/Uni lessons');
  });
}
