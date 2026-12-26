import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

// Keeping the index: upserts, moves, removals, recents.

void main() {
  test('an upsert replaces everything for a path', () {
    final index = makeIndex([
      Note('N.md', title: 'First', body: 'alpha [[X]]', tags: ['a'], tasks: [task('one')]),
    ]);
    final replacement = Note('N.md', title: 'Second', body: 'beta', tags: ['b']);
    index.upsert(replacement.path, DateTime(2026), replacement.metadata);
    expect(index.note(p('N.md'))?.title, 'Second');
    expect([for (final t in index.allTags()) t.tag], ['b']);
    expect(index.tasks(), isEmpty);
    expect(index.outgoingLinks(p('N.md')), isEmpty);
    expect(index.search('alpha'), isEmpty);
    expect(index.search('beta'), hasLength(1));
  });

  test('modification dates round-trip exactly', () {
    final date = DateTime.fromMicrosecondsSinceEpoch(1795000000123457);
    final index = NoteIndex.open()
      ..upsert(p('N.md'), date, const NoteMetadata())
      ..upsertFile(p('a.png'), VaultItemKind.image, date);
    expect(index.modifiedDate(p('N.md')), date);
    expect(index.modifiedDate(p('a.png')), date);
    expect(index.modifiedDate(p('none.md')), isNull);
    expect(index.stamps(), {p('N.md'): date.microsecondsSinceEpoch, p('a.png'): date.microsecondsSinceEpoch});
    expect(paths(index.allIndexedPaths()), ['N.md', 'a.png']); // code-unit order
  });

  test('upsertFile ignores notes and folders', () {
    final index = NoteIndex.open()
      ..upsertFile(p('x.md'), VaultItemKind.note, DateTime(2026))
      ..upsertFile(p('Folder'), VaultItemKind.folder, DateTime(2026));
    expect(index.allIndexedPaths(), isEmpty);
  });

  test('moving a note updates paths, titles and resolution', () {
    final index = makeIndex([
      Note('Old Name.md', body: 'x', tags: ['t'], tasks: [task('do it')]),
      Note('Titled.md', title: 'Real Title'),
      Note('A.md', body: '[[New Name]]'),
    ])
      ..move(p('Old Name.md'), p('Folder/New Name.md'))
      ..move(p('Titled.md'), p('Elsewhere.md'));
    expect(index.note(p('Old Name.md')), isNull);
    expect(index.note(p('Folder/New Name.md'))?.title, 'New Name');
    expect(index.note(p('Elsewhere.md'))?.title, 'Real Title');
    expect(paths(index.notesWithTag('t').map((n) => n.path)), ['Folder/New Name.md']);
    expect(index.tasks().first.path, p('Folder/New Name.md'));
    expect(index.backlinks(p('Folder/New Name.md')), hasLength(1));
    expect(index.search('new name', limit: 5).first.path, p('Folder/New Name.md'));
  });

  test('moving and removing folders', () {
    final index = makeIndex([Note('Proj/A.md'), Note('Proj/Sub/B.md'), Note('Projector.md')], files: ['Proj/pic.png'])
      ..move(p('Proj'), p('Archive/Proj'));
    expect(paths(index.allIndexedPaths())..sort(),
        ['Archive/Proj/A.md', 'Archive/Proj/Sub/B.md', 'Archive/Proj/pic.png', 'Projector.md']);
    index.remove(p('Archive'));
    expect(paths(index.allIndexedPaths()), ['Projector.md']);
    expect(index.search('file:a', limit: 5), isEmpty);
  });

  test('folder prefixes are exact, case included', () {
    final index = makeIndex([Note('proj/A.md'), Note('Proj2/B.md'), Note('Proj/C.md')])..remove(p('Proj'));
    expect(paths(index.allIndexedPaths()), ['Proj2/B.md', 'proj/A.md']);
  });

  test('removing a note', () {
    final index = makeIndex([Note('N.md', body: 'hello', tags: ['x'])])..remove(p('N.md'));
    expect(index.note(p('N.md')), isNull);
    expect(index.allTags(), isEmpty);
    expect(index.search('hello', limit: 5), isEmpty);
  });

  test('recent notes come newest first', () {
    final index = makeIndex([Note('A.md', modified: 1), Note('B.md', modified: 3), Note('C.md', modified: 2)]);
    expect(paths(index.recentNotes(2).map((n) => n.path)), ['B.md', 'C.md']);
    expect(index.recentNotes(0), isEmpty);
  });

  test('recent notes without a folder and a note: the limit counts the others', () {
    final index = makeIndex([
      Note('To-do.md', modified: 9),
      Note('Events/Work/Call.md', modified: 8),
      Note('Events.md', modified: 7),
      Note('Eventsful/A.md', modified: 6),
      Note('B.md', modified: 5),
    ]);
    expect(paths(index.recentNotes(2, without: ['Events', 'To-do.md']).map((n) => n.path)), [
      'Events.md',
      'Eventsful/A.md',
    ]);
  });

  test('the notes right in a folder, not in the folders inside it', () {
    final index = makeIndex([Note('A.md'), Note('F/B.md'), Note('F/G/C.md'), Note('f/D.md'), Note('F/E.md')]);
    expect(paths(index.notesIn(VaultPath.root).map((n) => n.path)), ['A.md']);
    expect(paths(index.notesIn(p('F')).map((n) => n.path)), ['F/B.md', 'F/E.md']);
    expect(paths(index.notesIn(p('f')).map((n) => n.path)), ['f/D.md'], reason: 'another folder');
    expect(paths(index.notesIn(p('F/G')).map((n) => n.path)), ['F/G/C.md']);
    expect(index.notesIn(p('None')), isEmpty);
  });

  test('link context needs the source', () {
    final index = NoteIndex.open();
    final a = Note('A.md', body: 'line one\nsee [[B]] here\nline three');
    index
      ..upsert(p('B.md'), DateTime(2026), const NoteMetadata())
      ..upsert(a.path, DateTime(2026), a.metadata, source: a.body);
    expect(index.backlinks(p('B.md')).first.context, 'see [[B]] here');
    index.upsert(a.path, DateTime(2026), a.metadata);
    expect(index.backlinks(p('B.md')).first.context, '');
  });

  test('paths are stored in NFC whatever the spelling', () {
    final index = NoteIndex.open()..indexNote(VaultPath('Café.md'), DateTime(2026), '# Café\nbody');
    expect(index.note(p('Café.md'))?.title, 'Café');
    expect(index.allIndexedPaths().single.value, 'Caf\u00e9.md');
  });

  test('indexNote parses: properties, tags, tasks, headings, block ids', () {
    const text = '---\naliases: [Start]\ntags: [proj]\n---\n# Welcome\n\n- [ ] Ship #release 📅 2026-12-01\n'
        'Para ^b1\n\n## Notes\nSee [[Other]].\n';
    final index = NoteIndex.open()..indexNote(p('W.md'), DateTime(2026), text);
    final note = index.note(p('W.md'))!;
    expect(note.title, 'Welcome');
    expect(note.aliases, ['Start']);
    expect(note.tags, ['proj', 'release']);
    expect(index.resolve('Start'), p('W.md'));
    expect(index.tasks().single.task.due, const LocalDate(2026, 12, 1));
    expect([for (final l in index.outgoingLinks(p('W.md'))) l.target.target], ['Other']);
  });

  test('indexNotes skips nothing on good input and counts writes', () {
    final index = NoteIndex.open();
    final before = index.writeCount;
    final done = index.indexNotes([(p('A.md'), DateTime(2026), 'a'), (p('B.md'), DateTime(2026), 'b')]);
    expect(paths(done), ['A.md', 'B.md']);
    expect(index.writeCount, greaterThan(before));
    expect(index.search('b'), hasLength(1));
  });
}
