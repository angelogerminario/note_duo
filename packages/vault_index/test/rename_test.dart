import 'package:test/test.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

// Rename plans: which links change, and how they are written.

/// Applies a plan to the notes' bodies as the app will: checking `expectedText`.
Map<String, String> apply(List<FileEdit> edits, Map<String, String> bodies) {
  final out = {...bodies};
  for (final e in edits) {
    final text = out[e.path.value];
    if (text == null) continue;
    if (e.expectedText != null && e.range.of(text) != e.expectedText) continue;
    out[e.path.value] = text.replaceRange(e.range.start, e.range.end, e.replacement);
  }
  return out;
}

Map<String, String> plan(List<Note> notes, {List<String> files = const [], required String from, required String to}) {
  final edits = makeIndex(notes, files: files).renamePlan(p(from), p(to));
  for (final e in edits) {
    expect(e.expectedText, isNotNull);
  }
  return apply(edits, {for (final n in notes) n.path.value: n.body});
}

void main() {
  test('heading, block and alias parts are kept', () {
    final out = plan([
      Note('Old.md'),
      Note('A.md', body: '[[Old]] [[Old#Goals]] [[Old#^b1|see]] ![[Old]] [[Old.md]]'),
    ], from: 'Old.md', to: 'New.md');
    expect(out['A.md'], '[[New]] [[New#Goals]] [[New#^b1|see]] ![[New]] [[New.md]]');
  });

  test('a reference link’s definition follows the rename (internal 1145)', () {
    final out = plan([
      Note('Old Plan.md'),
      Note('A.md', body: 'See [the plan][p] and [p][].\n\n[p]: Old%20Plan.md#Goals "Plan"\n'),
    ], from: 'Old Plan.md', to: 'New Plan.md');
    expect(out['A.md'], 'See [the plan][p] and [p][].\n\n[p]: New%20Plan.md#Goals "Plan"\n');
  });

  test('moved into a folder, the short form stays while unique', () {
    final out = plan([Note('Old.md'), Note('A.md', body: '[[Old]] and [[Old.md]]')],
        from: 'Old.md', to: 'Archive/Old.md');
    expect(out['A.md'], '[[Old]] and [[Old.md]]');
  });

  test('the full path when the new name is ambiguous', () {
    final out = plan([Note('Old.md'), Note('Work/Plan.md'), Note('A.md', body: '[[Old|alias]]')],
        from: 'Old.md', to: 'Home/Plan.md');
    expect(out['A.md'], '[[Home/Plan|alias]]');
  });

  test('path-style links get the full new path', () {
    final out = plan([Note('Projects/Old.md'), Note('A.md', body: '[[Projects/Old]] [[Projects/Old.md]]')],
        from: 'Projects/Old.md', to: 'Done/Renamed.md');
    expect(out['A.md'], '[[Done/Renamed]] [[Done/Renamed.md]]');
  });

  test('only links resolving to the renamed note change', () {
    final out = plan([Note('A/Plan.md'), Note('B/Plan.md'), Note('B/Linker.md', body: '[[Plan]] vs [[A/Plan]]')],
        from: 'A/Plan.md', to: 'A/Strategy.md');
    expect(out['B/Linker.md'], '[[Plan]] vs [[A/Strategy]]');
  });

  test('alias links are left alone', () {
    final out = plan([
      Note('Welcome.md', aliases: ['Start here']),
      Note('A.md', body: '[[Start here]] [[Welcome]]'),
    ], from: 'Welcome.md', to: 'Intro.md');
    expect(out['A.md'], '[[Start here]] [[Intro]]');
  });

  test('Markdown links keep relative style and encoding', () {
    final out = plan([
      Note('Notes/My Old.md'),
      Note('Notes/Sub/A.md', body: '[x](../My%20Old.md) [y](Notes/My%20Old.md) [z](./../My%20Old.md)'),
    ], from: 'Notes/My Old.md', to: 'Archive/My New.md');
    expect(out['Notes/Sub/A.md'],
        '[x](../../Archive/My%20New.md) [y](Archive/My%20New.md) [z](../../Archive/My%20New.md)');
  });

  test('Markdown links without .md stay without', () {
    final out = plan([Note('Notes/Old.md'), Note('Notes/A.md', body: '[x](./Old) [y](/Notes/Old)')],
        from: 'Notes/Old.md', to: 'Notes/Sub/New.md');
    expect(out['Notes/A.md'], '[x](./Sub/New) [y](/Notes/Sub/New)');
  });

  test('self-links are reported at the old path', () {
    final edits = makeIndex([Note('Old.md', body: 'Me: [[Old]]')]).renamePlan(p('Old.md'), p('New.md'));
    expect(paths(edits.map((e) => e.path)), ['Old.md']);
    expect(edits.single.replacement, 'New');
    expect(edits.single.expectedText, 'Old');
  });

  test('attachments and folders', () {
    final out = plan([
      Note('Proj/Plan.md'),
      Note('A.md', body: '![[pic.png]] [[Proj/Plan]] [[Plan]] [img](Proj/pic.png)'),
    ], files: ['Proj/pic.png'], from: 'Proj', to: 'Projects/2026');
    expect(out['A.md'], '![[pic.png]] [[Projects/2026/Plan]] [[Plan]] [img](Projects/2026/pic.png)');
  });

  test('edits are sorted for safe application', () {
    final edits = makeIndex([Note('Old.md'), Note('A.md', body: '[[Old]] [[Old]] [[Old]]')])
        .renamePlan(p('Old.md'), p('Brand New.md'));
    final starts = [for (final e in edits) e.range.start];
    expect(starts, hasLength(3));
    expect(starts, [...starts]..sort((a, b) => b - a));
  });

  test('a no-op rename', () {
    final index = makeIndex([Note('Old.md'), Note('A.md', body: '[[Old]]')]);
    expect(index.renamePlan(p('Old.md'), p('Old.md')), isEmpty);
    expect(index.renamePlan(p('Missing.md'), p('X.md')), isEmpty);
  });
}
