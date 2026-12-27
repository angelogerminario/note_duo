// Every example of the writing guide, read with the app's own parsers.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

void main() {
  final guide = utf8.decode(WritingGuide.bytes);
  final examples = {
    for (final m in RegExp(
      r'^`([^`\n]+)`:\n\n```\w+\n(.*?)^```$',
      multiLine: true,
      dotAll: true,
    ).allMatches(guide))
      m[1]!: m[2]!,
  };
  CalEvent event(String name) {
    final path = examples.keys.singleWhere((p) => p.contains(name));
    return readEvent(examples[path]!, path: path, calendar: VaultPath(path).parent!.value)!;
  }

  test('every example has its file’s name, one the app takes', () {
    expect('```'.allMatches(guide).length, examples.length * 2);
    for (final path in examples.keys) {
      expect(VaultPath.tryParse(path)?.value, path);
      for (final part in VaultPath(path).components) {
        expect(fileNameProblem(part), isNull, reason: part);
      }
    }
  });

  test('the front of the guide is read as properties', () {
    final properties = parseFrontmatter(guide.substring(0, frontmatterEnd(guide)), 0);
    expect(properties.map((p) => p.key), containsAll(['name', 'description', 'metadata']));
    final name = properties.firstWhere((p) => p.key == 'name').value as TextValue;
    expect(name.text, WritingGuide.path.parent!.name);
  });

  test('the note', () {
    final text = examples['Trips/Lisbon.md']!;
    final note = extractMetadata(text);
    expect(note.properties.map((p) => p.key), ['tags', 'rating', 'visited']);
    expect(note.tags, containsAll(['travel', 'summer', 'portugal']));
    expect(note.links.map((l) => l.target.target), containsAll(['Packing list', 'tram.jpg']));
    expect(note.tasks, hasLength(2));
    final hotel = parseTaskFields('Book the hotel 📅 2027-04-02 ⏫');
    expect(text, contains('- [ ] Book the hotel 📅 2027-04-02 ⏫'));
    expect(
      (hotel.text, hotel.due, hotel.priority),
      ('Book the hotel', LocalDate(2027, 4, 2), TaskPriority.high),
    );
  });

  test('the flashcards', () {
    final text = examples['Spanish/Greetings.md']!;
    expect(isFlashcardDeck(text), isTrue);
    final cards = parseFlashcards(text);
    expect(cards.map((c) => (c.section, c.front)), [('Greetings', 'Hello'), ('Greetings', 'Good morning')]);
    expect(cards.map((c) => c.back.trim()), ['Hola', 'Buenos días\n\nUntil about noon.']);
  });

  test('the board', () {
    final text = examples['Garden.md']!;
    expect(isKanbanBoard(text), isTrue);
    final lanes = parseKanban(text).lanes;
    expect(lanes.map((l) => (l.title, l.cards.length, l.complete)), [
      ('To Do', 2, false),
      ('Doing', 1, false),
      ('Done', 1, true),
    ]);
    expect(lanes.first.cards.last.text, 'Fix the fence\nThe part by the gate');
    expect(lanes.last.cards.single.checkedIn(text), isTrue);
  });

  test('the to-dos', () {
    final file = TodoFile(examples['To-do.md']!);
    expect(file.lists.map((l) => (l.title, l.open)), [('Inbox', 2), ('Groceries', 1)]);
    final [bank, parcel, _, bread] = file.all.toList();
    expect((bank.title, bank.due, bank.flagged), ('Call the bank', LocalDate(2027, 3, 4), true));
    expect(bank.reminder, isNotNull);
    expect((parcel.title, parcel.due), ('Pick up the parcel', LocalDate(2027, 3, 5)));
    expect(
      (parcel.place, parcel.link, parcel.notes),
      ('Mill Street 12, Springfield', 'https://example.com/parcel', 'Ask at the desk'),
    );
    expect((bread.done, bread.doneOn), (true, LocalDate(2027, 3, 1)));
  });

  test('the events', () {
    final dentist = event('Dentist');
    expect((dentist.title, dentist.calendar, dentist.allDay), ('Dentist', 'Events/Personal', false));
    expect((dentist.start, dentist.end), (DateTime(2027, 3, 12, 9, 30), DateTime(2027, 3, 12, 10, 15)));
    expect((dentist.location, dentist.reminder), ('Mill Street 12, Springfield', 30));
    expect(dentist.notes, 'Bring the X-rays.');

    final lake = event('Lake');
    expect((lake.allDay, lake.start, lake.end), (true, DateTime(2027, 7), DateTime(2027, 7, 3)));

    final call = event('Team call');
    expect((call.start, call.end), (DateTime(2027, 3, 1, 14), DateTime(2027, 3, 1, 14, 30)));
    expect(call.repeat, Repeat.custom);
    expect(call.days, {DateTime.monday, DateTime.thursday});
    expect(call.until, DateTime(2027, 6, 30));

    final rent = event('Rent');
    expect((rent.repeat, rent.start), (Repeat.monthly, DateTime(2027, 3, 28)));
    expect(rent.skipped, isEmpty);
  });

  test('the canvas', () {
    final canvas = CanvasDoc.decode(examples['Trips/Plan.canvas']!);
    expect(canvas.nodes.map((n) => n.content.runtimeType), [
      GroupContent,
      TextContent,
      FileContent,
      LinkContent,
    ]);
    final [group, tickets, note, _] = canvas.nodes;
    for (final card in [tickets, note]) {
      expect(group.frame.left < card.frame.left && group.frame.top < card.frame.top, isTrue);
      expect(card.frame.right < group.frame.right, isTrue);
      expect(card.frame.bottom < group.frame.bottom, isTrue);
    }
    expect(examples, contains((note.content as FileContent).path));
    final edge = canvas.edges.single;
    expect((edge.fromNode, edge.toNode, edge.label), (tickets.id, note.id, 'then'));
  });
}
