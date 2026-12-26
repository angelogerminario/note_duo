import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// A note's metadata, and the section under a heading.

void main() {
  test('Welcome fixture: title, tags, aliases, properties, links, tasks', () {
    final s = fixture('Welcome.md');
    final m = extractMetadata(s);
    expect(m.title, 'Welcome to Note Duo');
    expect(m.tags, ['welcome', 'guide', 'todo']);
    expect(m.aliases, ['Start here']);
    expect(m.property('created'), const DateValue(LocalDate(2026, 11, 8)));
    expect(m.property('pinned'), const CheckboxValue(true));
    expect(m.property('TAGS'), const ListValue(['welcome', 'guide']));

    final wiki = m.links.where((l) => l.kind == LinkKind.wikiLink).toList();
    expect(wiki.map((l) => l.target), const [
      WikiTarget('Projects/Duo App', alias: 'the Duo project'),
      WikiTarget('Projects/Duo App', heading: 'Layouts'),
      WikiTarget('Ideas', blockId: 'idea-fold'),
    ]);
    expect(wiki.map((l) => l.targetRange.of(s)), ['Projects/Duo App', 'Projects/Duo App', 'Ideas']);
    expect(wiki[0].range.of(s), '[[Projects/Duo App|the Duo project]]');

    expect(m.headings.map((h) => h.text), ['Welcome to Note Duo', 'Tasks', 'Math and diagrams']);
    expect(m.tasks.map((t) => t.status), [
      TaskStatus.todo,
      TaskStatus.inProgress,
      TaskStatus.done,
      TaskStatus.cancelled,
      TaskStatus.deferred,
    ]);
    final first = m.tasks[0];
    expect(first.text, 'Open the Tasks tab #todo');
    expect(first.due, const LocalDate(2026, 11, 10));
    expect(first.priority, TaskPriority.high);
    expect(first.tags, ['todo']);
    expect(first.headingPath, ['Welcome to Note Duo', 'Tasks']);
    expect(first.checkboxRange.of(s), ' ');
    expect(first.range.of(s), startsWith('- [ ] Open the Tasks tab'));
    expect(m.tasks[2].completed, const LocalDate(2026, 11, 8));
    expect(m.tasks[2].text, 'Install Note Duo');
    expect(m.tasks[4].due, const LocalDate(2026, 11, 15));

    expect(m.plainText, contains('Welcome to Note Duo'));
    expect(m.plainText, contains('Footnotes live at the bottom.'));
    expect(m.plainText, isNot(contains('**')));
    expect(m.plainText, isNot(contains('only shows in source mode')));
    expect(m.plainText, contains('Inline footnotes work too.'));
    expect(m.plainText, contains(r'\int_0^1'), reason: 'math body is searchable');
    expect(m.plainText, isNot(contains(r'$$')));
    expect(m.plainText, contains('let greeting'));
    expect(m.plainText, isNot(contains('```')));
    expect(m.plainText, contains('Unfold your phone'), reason: 'callout titles');
    expect(m.plainText, contains('Markdown ✅'), reason: 'table rows');
    expect(m.wordCount, greaterThan(50));
  });

  test('DuoApp fixture: typed properties, embed, highest-priority task', () {
    final m = extractMetadata(fixture('DuoApp.md'));
    expect(m.property('status'), const TextValue('in progress'));
    expect(m.property('due'), const DateValue(LocalDate(2026, 12, 1)));
    expect(m.property('rating'), const NumberValue(4));
    expect(m.property('done'), const CheckboxValue(false));
    expect(m.tags, ['project', 'ios']);
    expect(m.links.map((l) => l.kind), [LinkKind.embed]);
    expect(m.links[0].target.target, 'Ideas');
    expect(m.tasks, hasLength(1));
    expect(m.tasks[0].priority, TaskPriority.highest);
    expect(m.tasks[0].headingPath, ['Duo App', 'Embeds']);
    expect(m.tasks[0].text, 'Ship v1 #project');
  });

  test('Ideas fixture: block ids, nested tag, nested link', () {
    final m = extractMetadata(fixture('Ideas.md'));
    expect(m.blockIds, ['idea-fold']);
    expect(m.tags, ['area/design']);
    expect(m.links.map((l) => l.target.target), ['Welcome']);
    expect(m.plainText, isNot(contains('^idea-fold')));
  });

  test('YAML subset: quoted, block list, null, datetime, comments, block scalar, nested', () {
    const src =
        '---\n'
        'title: "Quoted: yes"\n'
        'list:\n'
        '  - a\n'
        '  - "b c"\n'
        'empty:\n'
        'when: 2026-11-08T14:30\n'
        'note: plain text # comment\n'
        'multi: |\n'
        '  line one\n'
        '  line two\n'
        'num: -2.5\n'
        'nested:\n'
        '  key: value\n'
        "flow: [x, 'y z', ]\n"
        '---\n'
        'body';
    final m = extractMetadata(src);
    expect(m.properties.map((p) => p.key), [
      'title',
      'list',
      'empty',
      'when',
      'note',
      'multi',
      'num',
      'nested',
      'flow',
    ]);
    expect(m.property('title'), const TextValue('Quoted: yes'));
    expect(m.property('list'), const ListValue(['a', 'b c']));
    expect(m.property('empty'), const NullValue());
    expect(m.property('when'), const DateTimeValue('2026-11-08T14:30'));
    expect(m.property('note'), const TextValue('plain text'));
    expect(m.property('multi'), const TextValue('line one\nline two'));
    expect(m.property('num'), const NumberValue(-2.5));
    expect(m.property('nested'), const TextValue('key: value'));
    expect(m.property('flow'), const ListValue(['x', 'y z']));
    expect(m.properties[1].range.of(src), 'list:\n  - a\n  - "b c"');
  });

  test('CRLF frontmatter ranges exclude the \\r', () {
    const src = '---\r\na: 1\r\nb: [x]\r\n---\r\n';
    final m = extractMetadata(src);
    expect(m.properties.map((p) => p.range.of(src)), ['a: 1', 'b: [x]']);
    expect(m.property('a'), const NumberValue(1));
  });

  test('tags merge frontmatter and inline, deduplicated ignoring case', () {
    expect(extractMetadata('---\ntags: [Project]\n---\n#project #Other\n\ntags text').tags, [
      'Project',
      'Other',
    ]);
    expect(extractMetadata('---\ntags: one, two\n---\n').tags, ['one', 'two']);
    expect(extractMetadata('---\ntag: "#solo"\n---\n').tags, ['solo']);
  });

  test('task depth, line numbers, checkbox ranges', () {
    const s = '- [ ] parent\n  - [ ] child\n- [x] done ✅ 2026-01-02\n\n1. [?] numbered';
    final tasks = extractMetadata(s).tasks;
    expect(tasks.map((t) => t.depth), [0, 1, 0, 0]);
    expect(tasks.map((t) => t.line), [0, 1, 2, 4]);
    expect(tasks.map((t) => t.checkboxRange.of(s)), [' ', ' ', 'x', '?']);
    expect(tasks[0].range.of(s), '- [ ] parent');
    expect(tasks[2].completed, const LocalDate(2026, 1, 2));
    expect(tasks[2].text, 'done');
    expect(tasks[3].status, TaskStatus.question);
  });

  test('task depth under bullets, through blank lines, reset by text at column 0', () {
    const s = '- a\n  - [ ] under a\n\n  - [ ] still under a\npara\n  - [ ] new list';
    expect(extractMetadata(s).tasks.map((t) => t.depth), [1, 1, 0]);
  });

  test('a task is under the item whose text column it reaches (CommonMark), not any less indented', () {
    const s = '1. [ ] d\n  - [ ] not under d\n   - [ ] beside it\n- [ ] p\n  - [ ] under p\n\t- [ ] under that';
    expect(extractMetadata(s).tasks.map((t) => t.depth), [0, 0, 0, 0, 1, 2]);
  });

  test('tasks in a callout; an emoji state', () {
    final tasks = extractMetadata('> [!todo]\n> - [ ] in callout\n- [😀] odd').tasks;
    expect(tasks.map((t) => t.text), ['in callout', 'odd']);
    expect(tasks[1].status, TaskStatus.other);
    expect(tasks[1].checkboxRange.length, 2);
  });

  test('recurrence and scheduled/start fields are stripped from task text', () {
    final t = extractMetadata('- [ ] Water plants 🔁 every week ⏳ 2026-11-09 🛫 2026-11-01 🔽').tasks.single;
    expect(t.text, 'Water plants');
    expect(t.scheduled, const LocalDate(2026, 11, 9));
    expect(t.start, const LocalDate(2026, 11, 1));
    expect(t.priority, TaskPriority.low);
  });

  test('Markdown links to vault files are indexed; web links are not', () {
    const s =
        '[x](Projects/Duo%20App.md#Layouts) [web](https://a.com) ![i](img/p.png) '
        '[m](mailto:a@b.c) [bad](100%.md)';
    final links = extractMetadata(s).links;
    expect(links.map((l) => l.kind), [LinkKind.markdown, LinkKind.markdown, LinkKind.markdown]);
    expect(links[0].target, const WikiTarget('Projects/Duo App', heading: 'Layouts'));
    expect(links[0].targetRange.of(s), 'Projects/Duo%20App.md');
    expect(links[1].target.target, 'img/p.png');
    expect(links[2].target.target, '100%', reason: 'a bad escape stays as written');
  });

  test('links and tags inside code or comments are ignored', () {
    final m = extractMetadata('```\n[[x]] #a\n```\n`[[y]]` %%[[z]] #b%%\n%%\n#c\n%%\n    [[w]] #d');
    expect(m.links, isEmpty);
    expect(m.tags, isEmpty);
  });

  test('plain text strips syntax; word count', () {
    final m = extractMetadata('# T\n\nSome **bold** and [[Note|alias]] %%secret%% `code`');
    expect(m.plainText, contains('Some bold and alias'));
    expect(m.plainText, isNot(contains('secret')));
    expect(m.wordCount, 6);
    expect(m.title, 'T');
  });

  test('headings: closing hashes, inline syntax, links and tags inside', () {
    final m = extractMetadata('## Sub ##\n# **Big** [[Link|L]] #t\n### C#');
    expect(m.headings.map((h) => (h.level, h.text)), [(2, 'Sub'), (1, 'Big L #t'), (3, 'C#')]);
    expect(m.title, 'Big L #t');
    expect(m.links.single.target.target, 'Link');
    expect(m.tags, ['t']);
  });

  test('section under a heading runs to the next heading of the same level', () {
    const note = '# Top\nintro\n## Plan\nfirst\n### Detail\ndeep\n## Other\nlast\n';
    expect(headingSection(note, '#Plan'), '## Plan\nfirst\n### Detail\ndeep');
    expect(headingSection(note, 'detail'), '### Detail\ndeep');
    expect(headingSection(note, 'Other'), '## Other\nlast');
    expect(headingSection(note, '#Top'), note.trim());
    expect(headingSection(note, '#Missing'), isNull);
  });

  test('a block id names its paragraph, its list item with nested items, or the block above', () {
    const note =
        'Intro\nPara one\nline two ^p\n\n- item ^i\n  - child\n- next\n\n> quote\n> more\n\n^q\n\n'
        '| a |\n| - |\n| 1 |\n\n^t\n';
    expect(blockSection(note, 'p'), 'Intro\nPara one\nline two');
    expect(blockSection(note, 'i'), '- item\n  - child');
    expect(blockSection(note, 'q'), '> quote\n> more');
    expect(blockSection(note, 't'), '| a |\n| - |\n| 1 |');
    expect(blockSection(note, 'missing'), isNull);
    expect(blockSection('Not a^p\n', 'p'), isNull, reason: 'the marker follows a space');
  });

  test('task fields: dates need YYYY-MM-DD, a lone emoji stays text', () {
    final f = parseTaskFields('Pay 📅 soon ✅ 2026-13-01 🔺️ done');
    expect(f.text, 'Pay 📅 soon ✅ 2026-13-01 done');
    expect(f.priority, TaskPriority.highest);
    expect(f.due, isNull);
  });

  test('task field spans: UTF-16 ranges of each field, a recurrence up to the next field', () {
    const s = 'Pay 😀 rent 📅 2026-12-01 ⏫ 🔁 every month ✅️2026-12-02 tail';
    final spans = taskFieldSpans(s);
    expect(spans.map((f) => f.kind), [
      TaskFieldKind.due,
      TaskFieldKind.priority,
      TaskFieldKind.recurrence,
      TaskFieldKind.done,
    ]);
    expect(s.substring(spans[0].start, spans[0].end), '📅 2026-12-01');
    expect(spans[0].date, const LocalDate(2026, 12, 1));
    expect(s.substring(spans[1].start, spans[1].end), '⏫');
    expect(spans[1].priority, TaskPriority.high);
    expect(s.substring(spans[2].start, spans[2].end), '🔁 every month', reason: 'trailing space is text');
    expect(spans[2].rule, 'every month');
    expect(s.substring(spans[3].start, spans[3].end), '✅️2026-12-02');
    expect(taskFieldSpans('Pay 📅 soon'), isEmpty, reason: 'no date: the emoji is text');
    expect(taskFieldSpans('Call ⏰ 2026-12-18 14:30 📅 2026-12-19').map((s) => (s.kind, s.date?.iso, s.minutes)), [
      (TaskFieldKind.reminder, '2026-12-18', 14 * 60 + 30),
      (TaskFieldKind.due, '2026-12-19', null),
    ]);
    final call = parseTaskFields('Call ⏰ 2026-12-18 at noon');
    expect((call.text, call.reminder), ('Call at noon', (day: const LocalDate(2026, 12, 18), minutes: null)));
    expect(parseTaskFields(s).text, 'Pay 😀 rent tail');
    expect(parseTaskFields(s).due, const LocalDate(2026, 12, 1));
    expect(parseTaskFields(s).completed, const LocalDate(2026, 12, 2));
  });

  test('LocalDate parses and orders days', () {
    expect(LocalDate.tryParse('2026-02-03'), const LocalDate(2026, 2, 3));
    expect(LocalDate.tryParse('2026-2-3'), isNull);
    expect(LocalDate.tryParse('2026-00-10'), isNull);
    expect(const LocalDate(2026, 1, 31).compareTo(const LocalDate(2026, 2, 1)), isNegative);
    expect(const LocalDate(7, 1, 2).iso, '0007-01-02');
  });

  test('a heading\'s plain text drops its syntax and closing hashes', () {
    String plain(String line) {
      final b = splitBlocks(line).single;
      return headingPlainText(b.source, b.prefixLength, b.contentEnd);
    }

    expect(plain('## Plain'), 'Plain');
    expect(plain('# **Bold** and `code` ##'), 'Bold and code');
    expect(plain('### See [[Other note|the other]] and [[Plan#Goals]]'), 'See the other and Plan > Goals');
    expect(plain('# [A link](https://example.com) #tag'), 'A link #tag');
    expect(plain('# Ends with C#'), 'Ends with C#');
  });
}
