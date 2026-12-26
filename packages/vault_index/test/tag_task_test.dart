import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

// Tags, tasks and text properties.

void main() {
  group('properties', () {
    test('notes with a text property: the decks of flashcards', () {
      final index = NoteIndex.open();
      addTearDown(index.close);
      final at = DateTime(2026, 11, 27);
      index.indexNote(p('Deck.md'), at, '---\nnoteduo: flashcards\n---\n> [!question]- Q\n> A\n');
      index.indexNote(p('Cased.md'), at, '---\nNoteDuo: " Flashcards "\n---\n');
      index.indexNote(p('Other.md'), at, '---\nnoteduo: board\n---\n');
      index.indexNote(p('List.md'), at, '---\nnoteduo: [flashcards]\n---\n');
      index.indexNote(p('Plain.md'), at, 'noteduo: flashcards\n');
      expect(paths(index.notesWithProperty('noteduo', 'flashcards')), ['Cased.md', 'Deck.md']);
      index.indexNote(p('Deck.md'), at, 'No longer a deck.');
      expect(paths(index.notesWithProperty('noteduo', 'flashcards')), ['Cased.md']);
    });
  });

  group('tags', () {
    final index = makeIndex([
      Note('A.md', tags: ['area/design', 'todo'], modified: 3),
      Note('B.md', tags: ['Area', '#todo'], modified: 2),
      Note('C.md', tags: ['areas', 'area/design/ui'], modified: 1),
    ]);

    test('counts include nested parents', () {
      final counts = index.allTags();
      final byTag = {for (final c in counts) c.tag.toLowerCase(): c.count};
      expect(byTag['area'], 3); // A (child), B (direct), C (grandchild)
      expect(byTag['area/design'], 2);
      expect(byTag['area/design/ui'], 1);
      expect(byTag['areas'], 1);
      expect(byTag['todo'], 2); // "#todo" normalized
      final keys = [for (final c in counts) c.tag.toLowerCase()];
      expect(keys, [...keys]..sort());
    });

    test('notes with a tag include children, not prefix words', () {
      expect(paths(index.notesWithTag('#area').map((n) => n.path)), ['A.md', 'B.md', 'C.md']); // newest first
      expect(paths(index.notesWithTag('area/design').map((n) => n.path)), ['A.md', 'C.md']);
      expect(index.notesWithTag('are'), isEmpty);
      expect(index.notesWithTag(''), isEmpty);
    });

    test('summaries carry tags, aliases and the excerpt', () {
      final index = makeIndex([
        Note('Note.md', title: 'Title', body: 'Title\n\nFirst   line of\ttext.', tags: ['x', 'y'], aliases: ['N']),
      ]);
      final note = index.note(p('Note.md'))!;
      expect(note.title, 'Title');
      expect(note.tags, ['x', 'y']);
      expect(note.aliases, ['N']);
      expect(note.excerpt, 'First line of text.');
    });

    test('the title falls back to the stem', () {
      expect(makeIndex([Note('Folder/My Note.md')]).note(p('Folder/My Note.md'))?.title, 'My Note');
    });
  });

  group('tasks', () {
    final index = makeIndex([
      Note('Projects/A.md', tags: [
        'project'
      ], tasks: [
        task('Ship',
            line: 4,
            due: '2026-12-01',
            priority: TaskPriority.highest,
            tags: ['release'],
            headingPath: ['Plan', 'Now'],
            depth: 1),
        task('Later thing', line: 6),
        task('Done thing', state: 'x', line: 7, due: '2026-11-01'),
      ]),
      Note('B.md', tasks: [
        task('Urgent', line: 1, due: '2026-11-10', priority: TaskPriority.high),
        task('Same day low', line: 2, due: '2026-11-10', priority: TaskPriority.low),
        task('Question', state: '?', line: 3),
        task('Cancelled', state: '-', line: 4),
      ]),
    ]);

    List<String> texts(List<IndexedTask> tasks) => [for (final t in tasks) t.task.text];

    test('ordered by due date, priority, path, line', () {
      expect(texts(index.tasks()), ['Urgent', 'Same day low', 'Ship', 'Question', 'Later thing']);
    });

    test('completed ones included on request', () {
      final tasks = index.tasks(const TaskQuery(includeCompleted: true));
      expect(tasks, hasLength(7));
      expect(tasks.first.task.text, 'Done thing');
    });

    test('filters', () {
      expect(texts(index.tasks(const TaskQuery(tag: 'release'))), ['Ship']);
      // The note's tags count too.
      expect(texts(index.tasks(const TaskQuery(tag: '#project'))), ['Ship', 'Later thing']);
      expect(index.tasks(TaskQuery(path: p('Projects'))), hasLength(2));
      expect(texts(index.tasks(const TaskQuery(dueOnOrBefore: LocalDate(2026, 11, 30)))), ['Urgent', 'Same day low']);
    });

    test('fields round-trip', () {
      final ship = index.tasks(const TaskQuery(tag: 'release')).single;
      expect(ship.path, p('Projects/A.md'));
      expect(ship.noteTitle, 'A');
      expect(ship.task.status, TaskStatus.todo);
      expect(ship.task.line, 4);
      expect(ship.task.due, const LocalDate(2026, 12, 1));
      expect(ship.task.priority, TaskPriority.highest);
      expect(ship.task.tags, ['release']);
      expect(ship.task.headingPath, ['Plan', 'Now']);
      expect(ship.task.depth, 1);
      expect(ship.task.checkboxRange, const SourceRange(3, 4));
      expect(ship.id, 'Projects/A.md#L4');
      expect(index.tasks().firstWhere((t) => t.task.text == 'Question').task.status, TaskStatus.question);
    });
  });
}
