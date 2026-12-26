// The vault's events (internal 892, 902, 914): every calendar folder's notes read through the
// vault and kept up to date as it changes; writes only the keys that changed, renames when the
// name would change with the links following, "this time only" as a skipped day and a note of
// its own whose `series:` link follows its series. Mock files in memory (planner's mock).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import 'support.dart';

final _today = DateTime(2026, 11, 30); // a Monday

bool _loaded(AsyncValue<EventNotes> v) => v.hasValue && !v.isLoading && v.requireValue.events.isNotEmpty;

CalEvent _named(EventNotes notes, String title) => notes.events.values.firstWhere((e) => e.title == title);

void main() {
  test('every calendar folder read: its events, its colour, notes that are not events left alone', () async {
    final files = mockPlannerFiles(_today);
    final (c, _) = await plannerVault({
      ...files,
      'Events/Personal/Packing list.md': '- [ ] Socks\n', // no day: not an event
      'Events/Work/Old/2026-01-05 Kickoff.md': '---\ntitle: Kickoff\ndate: 2026-01-05\n---\n', // too deep
      'Events/Empty/.keep.md': '',
    });
    final notes = (await until(c, eventNotesProvider, _loaded)).requireValue;
    final paths = files.keys.where((p) => p.endsWith('.md') && p.startsWith('Events/')).toSet();
    expect(notes.events.keys.toSet(), paths);
    expect(notes.others, {'Events/Personal/Packing list.md'});
    expect(notes.folders, {...mockCalendars.keys, 'Events/Empty'});
    final calendars = await until(c, calendarsProvider, (l) => l.any((cal) => cal.color != null));
    expect({for (final cal in calendars) cal.id: cal.color}, {...mockCalendars, 'Events/Empty': null});
  });

  test('a new event is written as the plugin names it and shows up', () async {
    final (c, session) = await plannerVault({
      'Events/Personal/2026-12-02 Dentist.md': '---\ndate: 2026-12-02\n---\n',
    });
    await until(c, eventNotesProvider, _loaded);
    final event = CalEvent(
      id: '',
      calendar: 'Events/Personal',
      title: 'Dentist',
      start: DateTime(2026, 12, 2, 9, 30),
      end: DateTime(2026, 12, 2, 10),
    );
    final path = await c.read(eventWritesProvider)!.create(event);
    expect(path, 'Events/Personal/2026-12-02 Dentist 2.md');
    expect(await session.vault.readText(VaultPath(path)), eventNote(event));
    final notes = await until(c, eventNotesProvider, (v) => v.requireValue.events.containsKey(path));
    expect(notes.requireValue.events[path]!.title, 'Dentist');
  });

  test('an edit changes only its keys; a new title renames the note and the links follow', () async {
    const note =
        '---\ntitle: Dentist\nallDay: false\ntype: single\ndate: 2026-12-02\nstartTime: 09:30\n'
        'endTime: 10:00\nmood: calm\n---\n\nBring the X-rays.\n';
    final (c, session) = await plannerVault({
      'Events/Personal/2026-12-02 Dentist.md': note,
      'Plan.md': 'See [[2026-12-02 Dentist]].',
    });
    final dentist = _named((await until(c, eventNotesProvider, _loaded)).requireValue, 'Dentist');
    final writes = c.read(eventWritesProvider)!;
    // A colour: no rename, one line added where the schema has it.
    await writes.update(dentist, dentist.copyWith(color: 'red'));
    final coloured = await session.vault.readText(VaultPath(dentist.id));
    expect(coloured, note.replaceFirst('endTime: 10:00\n', 'endTime: 10:00\ncolor: red\n'));
    final red = dentist.copyWith(color: 'red');
    final path = await writes.update(red, red.copyWith(title: 'Dentist check-up'));
    expect(path, 'Events/Personal/2026-12-02 Dentist check-up.md');
    expect(await session.vault.exists(VaultPath(dentist.id)), isFalse);
    expect(await session.vault.readText(VaultPath('Plan.md')), 'See [[2026-12-02 Dentist check-up]].');
    final notes = await until(c, eventNotesProvider, (v) => v.requireValue.events.containsKey(path));
    expect(notes.requireValue.events.keys, [path]);
  });

  test('this time only: the series skips the day, a note of its own names it, and follows it', () async {
    final (c, session) = await plannerVault(mockPlannerFiles(_today));
    final writes = c.read(eventWritesProvider)!;
    final italian = _named((await until(c, eventNotesProvider, _loaded)).requireValue, 'Italian class');
    final tuesday = DateTime(2026, 12, 1);
    expect(italian.on(tuesday), isNotNull);
    final once = italian.detached(tuesday);
    final single = await writes.changeOnce(
      italian,
      tuesday,
      once.copyWith(start: once.start.add(const Duration(hours: 1))),
    );
    // A day left out: the series is an rrule now, its note's name kept (FILE_FORMATS.md: only
    // the title, the day or the repeat rename it).
    var notes = (await until(
      c,
      eventNotesProvider,
      (v) => v.requireValue.events.containsKey(single),
    )).requireValue;
    final series = notes.events.values.firstWhere((e) => e.title == 'Italian class' && e.series == null);
    expect(series.id, italian.id);
    expect(await session.vault.readText(VaultPath(series.id)), contains('type: rrule'));
    expect(series.skipped, {tuesday});
    expect(series.on(tuesday), isNull);
    expect(notes.events[single]!.series, series.id);
    expect(
      await session.vault.readText(VaultPath(single)),
      contains('series: "[[${series.id.replaceAll('.md', '')}]]"'),
    );
    // The series renamed: the single's link follows (the index doesn't read links in properties).
    final renamed = await writes.update(series, series.copyWith(title: 'Italian B1'));
    notes = (await until(
      c,
      eventNotesProvider,
      (v) => v.requireValue.events[single]?.series == renamed,
    )).requireValue;
    expect(notes.events[single]!.series, renamed);
  });

  test('a calendar renamed: its events move, their series links follow', () async {
    final (c, session) = await plannerVault(mockPlannerFiles(_today));
    final writes = c.read(eventWritesProvider)!;
    final notes = (await until(c, eventNotesProvider, _loaded)).requireValue;
    final moved = notes.events.values.firstWhere((e) => e.series != null);
    expect(moved.calendar, 'Events/Work');
    final job = await writes.renameCalendar('Events/Work', 'Job');
    expect(job, 'Events/Job');
    final after = (await until(
      c,
      eventNotesProvider,
      (v) => v.requireValue.events.values.any((e) => e.series?.startsWith('Events/Job/') ?? false),
    )).requireValue;
    final single = after.events.values.firstWhere((e) => e.series != null);
    expect(after.events.containsKey(single.series), isTrue);
    expect(after.folders, contains('Events/Job'));
    expect(after.folders, isNot(contains('Events/Work')));
    expect(await session.vault.exists(VaultPath(single.series!)), isTrue);
  });

  test('a note open in a tab is edited through its document: its unsaved words stay', () async {
    final (c, _) = await plannerVault({
      'Events/Personal/2026-12-02 Dentist.md':
          '---\ntitle: Dentist\ndate: 2026-12-02\nallDay: true\n---\n\nNotes\n',
    });
    final dentist = _named((await until(c, eventNotesProvider, _loaded)).requireValue, 'Dentist');
    final path = VaultPath(dentist.id);
    final document = (await until(c, noteDocumentProvider(path), (d) => d.value != null)).requireValue!;
    final end = document.doc.text.length;
    document.apply(DocEdit(end, end, 'Typed here.\n', TextSel.collapsed(end + 12)));
    await c.read(eventWritesProvider)!.update(dentist, dentist.copyWith(location: 'Dental practice'));
    expect(document.doc.text, contains('location: Dental practice\n'));
    expect(document.doc.text, endsWith('Notes\nTyped here.\n'));
  });

  test('deleted: to the trash, out of the calendar', () async {
    final (c, session) = await plannerVault(mockPlannerFiles(_today));
    final haircut = _named((await until(c, eventNotesProvider, _loaded)).requireValue, 'Haircut');
    await c.read(eventWritesProvider)!.delete(haircut);
    await until(c, eventNotesProvider, (v) => !v.requireValue.events.containsKey(haircut.id));
    expect(await session.vault.exists(VaultPath(haircut.id)), isFalse);
  });

  test('a new calendar with its colour; a colour changed keeps the icon', () async {
    final (c, session) = await plannerVault({});
    final writes = c.read(eventWritesProvider)!;
    final id = await writes.createCalendar('Book club', color: 'green');
    expect(id, 'Events/Book club');
    await session.vault.setFolderLook(VaultPath(id), const FolderLook(icon: 'book', color: 'green'));
    await writes.setCalendarColor(id, 'pink');
    expect((await session.vault.folderLooks())[VaultPath(id)], const FolderLook(icon: 'book', color: 'pink'));
    final calendars = await until(c, calendarsProvider, (l) => l.any((cal) => cal.color == 'pink'));
    expect(calendars.single.id, id);
  });

  test('many notes are read in a worker isolate, all of them', () async {
    final files = {
      for (var i = 0; i < 120; i++)
        'Events/Personal/2026-12-${(i % 28 + 1).toString().padLeft(2, '0')} Talk $i.md':
            '---\ntitle: Talk $i\ndate: 2026-12-${(i % 28 + 1).toString().padLeft(2, '0')}\nallDay: true\n---\n\n${'words ' * 60}\n',
    };
    expect(files.values.fold(0, (n, t) => n + t.length), greaterThan(32 * 1024));
    final (c, _) = await plannerVault(files);
    final notes = (await until(c, eventNotesProvider, _loaded)).requireValue;
    expect(notes.events.length, 120);
  });
}
