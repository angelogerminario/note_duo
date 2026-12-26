// To-do.md read and changed in slices (FILE_FORMATS.md "The to-do list"): the more lines, the
// flag, a vault without the note.
import 'package:obsidian_md/obsidian_md.dart';
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime(2026, 11, 27); // a Friday
  const day = LocalDate(2026, 11, 27);

  test('its headings are lists, its checkboxes to-dos with their days', () {
    final file = TodoFile(mockTodo(today));
    expect([for (final l in file.lists) l.title], ['Inbox', 'Home', 'Work', 'Groceries']);
    final bank = file.lists[0].items[0];
    expect(bank.title, 'Call the bank about the new card');
    expect(bank.due, const LocalDate(2026, 11, 25));
    expect(bank.isLate(day), isTrue);
    expect(file.lists[0].items[2].flagged, isTrue);
    final recycling = file.lists[1].items.last;
    expect((recycling.done, recycling.doneOn), (true, const LocalDate(2026, 11, 26)));
  });

  test('more lines: the place, the link, the notes', () {
    final parcel = TodoFile(mockTodo(today)).all.firstWhere((t) => t.title == 'Pick up the parcel');
    expect(parcel.due, const LocalDate(2026, 11, 30));
    expect(parcel.place, 'Post office, Mill Street 4');
    expect(parcel.link, 'https://track.example.com/4471');
    expect(parcel.notes, 'Ticket 4471, ask at the desk');
  });

  test('ticking writes the check and the day, unticking takes both back; the rest is untouched', () {
    final text = mockTodo(today);
    final file = TodoFile(text);
    final ticked = file.toggled(file.lists[0].items[1], day);
    expect(ticked, contains('- [x] Book the car’s service 📅 2026-11-27 ✅ 2026-11-27\n'));
    final again = TodoFile(ticked);
    expect(again.toggled(again.lists[0].items[1], day), text);
  });

  test('a day set, changed and cleared on its line', () {
    final file = TodoFile(mockTodo(today));
    final desk = file.lists[0].items[4];
    final dated = TodoFile(file.withDue(desk, const LocalDate(2026, 12, 1)));
    expect(dated.text, contains('- [ ] Look into a standing desk 📅 2026-12-01\n'));
    final moved = TodoFile(dated.withDue(dated.lists[0].items[4], const LocalDate(2026, 12, 3)));
    expect(moved.lists[0].items[4].due, const LocalDate(2026, 12, 3));
    expect(moved.withDue(moved.lists[0].items[4], null), file.text);
  });

  test('the flag writes ⏫ and takes it back', () {
    final file = TodoFile(mockTodo(today));
    final flagged = TodoFile(file.withPriority(file.lists[0].items[0], TaskPriority.high));
    expect(flagged.text, contains('- [ ] Call the bank about the new card 📅 2026-11-25 ⏫\n'));
    expect(flagged.lists[0].items[0].flagged, isTrue);
    expect(flagged.withPriority(flagged.lists[0].items[0], TaskPriority.normal), file.text);
    final landlord = file.lists[0].items[2];
    expect(
      file.withPriority(landlord, TaskPriority.normal),
      contains('- [ ] Answer the landlord 📅 2026-11-27\n'),
    );
  });

  test('added, renamed, moved, deleted; a new list', () {
    var file = TodoFile(mockTodo(today));
    file = TodoFile(file.added('Eggs', list: 3, due: day));
    expect(file.lists[3].items.last.title, 'Eggs');
    expect(file.text, contains('- [ ] Bread\n- [ ] Eggs 📅 2026-11-27\n'));
    file = TodoFile(file.renamed(file.lists[3].items.last, 'Six eggs'));
    expect(file.text, contains('- [ ] Six eggs 📅 2026-11-27\n'));
    file = TodoFile(file.moved(file.lists[3].items.last, 1));
    expect(file.lists[1].items.last.title, 'Six eggs');
    file = TodoFile(file.deleted(file.lists[1].items.last));
    expect(file.all.where((t) => t.title == 'Six eggs'), isEmpty);
    file = TodoFile(file.withList('Garden'));
    expect(file.lists.last.title, 'Garden');
    expect(TodoFile(file.added('Rake the leaves', list: 4)).lists[4].items.single.title, 'Rake the leaves');
    expect(TodoFile(file.added('Stamps')).lists[0].items.last.title, 'Stamps', reason: 'no list: the first');
  });

  test('a new one with more lines; the more lines changed and taken out', () {
    var file = TodoFile(mockTodo(today));
    file = TodoFile(
      file.added('Vet', list: 1, place: 'Animal clinic', notes: 'Bring the booklet\nAnd the leash'),
    );
    expect(
      file.text,
      contains('- [ ] Vet\n    📍 Animal clinic\n    Bring the booklet\n    And the leash\n'),
    );
    final vet = file.lists[1].items.last;
    expect((vet.place, vet.notes), ('Animal clinic', 'Bring the booklet\nAnd the leash'));
    file = TodoFile(file.withDetails(vet, link: 'https://vet.example.com'));
    expect(file.text, contains('- [ ] Vet\n    https://vet.example.com\n\n\n## Work'));
    expect(file.lists[1].items.last.link, 'https://vet.example.com');
    file = TodoFile(file.withDetails(file.lists[1].items.last));
    expect(file.text, contains('- [ ] Vet\n\n\n## Work'));
  });

  test('a list renamed, a list taken out with its to-dos', () {
    final file = TodoFile(mockTodo(today));
    expect(TodoFile(file.listRenamed(3, 'Shopping')).lists[3].title, 'Shopping');
    final without = TodoFile(file.listDeleted(2));
    expect([for (final l in without.lists) l.title], ['Inbox', 'Home', 'Groceries']);
  });

  test('a vault without To-do.md: the first to-do makes it, in an Inbox', () {
    expect(TodoFile('').added('Call mum', due: day), '## Inbox\n\n- [ ] Call mum 📅 2026-11-27\n');
    expect(TodoFile('Some words\n').added('Call mum'), 'Some words\n\n## Inbox\n\n- [ ] Call mum\n');
    expect(TodoFile('').withList('Work'), '## Work\n', reason: 'a list first');
    expect(TodoFile('Some words').withList('Work'), 'Some words\n\n## Work\n');
    expect(TodoFile(TodoFile('').withList('Work')).added('Call mum'), '## Work\n- [ ] Call mum\n');
  });

  test('a to-do found again after a change: renamed, moved, the nearest of two alike', () {
    const text = '## Inbox\n\n- [ ] Milk\n- [ ] Bread\n- [ ] Milk\n\n## Home\n\n- [ ] Fix the tap\n';
    final file = TodoFile(text);
    final second = file.lists[0].items[2];
    final ticked = TodoFile(file.toggled(file.lists[0].items[1], day));
    expect(ticked.findAgain(second)?.at, greaterThan(file.lists[0].items[1].at), reason: 'the second Milk');
    final renamed = TodoFile(file.renamed(second, 'Oat milk'));
    expect(renamed.findAgain(second, title: 'Oat milk')?.title, 'Oat milk');
    final moved = TodoFile(file.moved(second, 1));
    expect(moved.findAgain(second, list: 1)?.list, 1);
    expect(TodoFile(file.deleted(file.lists[1].items[0])).findAgain(file.lists[1].items[0]), isNull);
  });

  group('a reminder (⏰)', () {
    const at = (day: LocalDate(2026, 12, 18), minutes: 14 * 60 + 30);
    String lineOf(String text) => TodoFile(text).all.single.card.text;
    String set(String line, [TaskReminder? reminder = at]) {
      final file = TodoFile('## Inbox\n\n- [ ] $line\n');
      return lineOf(file.withReminder(file.all.single, reminder));
    }

    test('goes after the words, the day next to it, the flag last', () {
      expect(set('Call mum'), 'Call mum ⏰ 2026-12-18 14:30');
      expect(set('Call mum 📅 2026-12-19 ⏫'), 'Call mum ⏰ 2026-12-18 14:30 📅 2026-12-19 ⏫');
      expect(set('Call mum 🔺 📅 2026-12-19'), 'Call mum ⏰ 2026-12-18 14:30 📅 2026-12-19 🔺');
      expect(set('Call mum ⏫'), 'Call mum ⏰ 2026-12-18 14:30 ⏫');
      final file = TodoFile('## Inbox\n\n- [ ] Call mum ⏰ 2026-12-18 14:30 ⏫\n');
      expect(
        lineOf(file.withDue(file.all.single, const LocalDate(2026, 12, 19))),
        'Call mum ⏰ 2026-12-18 14:30 📅 2026-12-19 ⏫',
      );
    });

    test('is read, changed and taken back', () {
      final todo = TodoFile('## Inbox\n\n- [ ] Call mum ⏰ 2026-12-18 14:30 📅 2026-12-19\n').all.single;
      expect((todo.title, todo.reminder, todo.due), ('Call mum', at, const LocalDate(2026, 12, 19)));
      const later = (day: LocalDate(2027, 1, 2), minutes: null);
      expect(set('Call mum ⏰ 2026-12-18 14:30 📅 2026-12-19', later), 'Call mum ⏰ 2027-01-02 📅 2026-12-19');
      expect(set('Call mum ⏰ 2026-12-18 14:30 📅 2026-12-19', null), 'Call mum 📅 2026-12-19');
      expect(set('Call mum', null), 'Call mum');
    });

    test('is written with a new to-do', () {
      final text = TodoFile('').added('Call mum', reminder: at, due: at.day, priority: TaskPriority.highest);
      expect(text, '## Inbox\n\n- [ ] Call mum ⏰ 2026-12-18 14:30 📅 2026-12-18 🔺\n');
      expect(TodoFile(text).all.single.urgent, isTrue);
    });
  });

  test('a block id stays at the end of the line', () {
    const text = '## Inbox\n\n- [ ] Call mum 📅 2026-11-27 ^abc123\n';
    final file = TodoFile(text);
    expect(
      file.toggled(file.all.single, day),
      '## Inbox\n\n- [x] Call mum 📅 2026-11-27 ✅ 2026-11-27 ^abc123\n',
    );
  });

  group('a to-do followed through changes', () {
    const text = '## Inbox\n\n- [ ] One\n- [ ] Two 📅 2026-12-02\n\n## Home\n\n- [ ] Three\n';
    final was = TodoFile(text), two = was.lists[0].items[1];

    test('only its own line changed: what stands in its place', () {
      final now = TodoFile(text.replaceFirst('Two', 'Both').replaceFirst('- [ ] Three', '- [x] Three'));
      expect(now.findAgain(two), isNull);
      expect(now.changedInPlace(was, two)?.title, 'Both');
    });

    test('another changed too, one gone, or its list renamed: null, never another to-do', () {
      for (final other in [
        text.replaceFirst('Two', 'Both').replaceFirst('One', 'First'),
        text.replaceFirst('- [ ] Two 📅 2026-12-02\n', ''),
        text.replaceFirst('Two', 'Both').replaceFirst('## Inbox', '## Box'),
      ]) {
        expect(TodoFile(other).changedInPlace(was, two), isNull, reason: other);
      }
    });

    test('a link typed without its scheme', () {
      expect(TodoFile.asLink(' dentist.example/a?b=1 '), 'https://dentist.example/a?b=1');
      expect(TodoFile.asLink('https://dentist.example'), 'https://dentist.example');
      expect(TodoFile.asLink('tel:555'), 'tel:555');
      expect(TodoFile.asLink('the blue one'), 'the blue one');
      expect(TodoFile.asLink('sam@example.com'), 'sam@example.com');
    });
  });
}
