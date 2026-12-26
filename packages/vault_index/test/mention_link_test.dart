import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

// Linking an unlinked mention (Obsidian's "Link"): the mention's plain-text range back
// to the note's source, refused when the note changed around it.

final _t = DateTime.fromMillisecondsSinceEpoch(1000000);

List<UnlinkedMention> mentionsOf(String target, Map<String, String> notes) {
  final index = NoteIndex.open();
  addTearDown(index.close);
  for (final MapEntry(:key, :value) in notes.entries) {
    index.upsert(VaultPath(key), _t, extractMetadata(value), source: value);
  }
  return index.unlinkedMentions(VaultPath(target));
}

void main() {
  const note = '---\nup: x\n---\n# Log\n\nMet **Ana** about the duo app.\n\n> The Duo App, again.\n';
  final notes = {'Duo App.md': '# Duo App\n', 'Log.md': note};

  test('each mention found in the source, words as written', () {
    final mentions = mentionsOf('Duo App.md', notes);
    expect([for (final m in mentions) mentionInSource(note, m)?.of(note)], ['duo app', 'Duo App']);
    expect(mentionInSource(note, mentions.first)!.start, note.indexOf('duo app'));
  });

  test('none once the note changed around it', () {
    final m = mentionsOf('Duo App.md', notes).first;
    expect(mentionInSource(note.replaceFirst('Met', 'Saw'), m), isNull, reason: 'its line changed');
    expect(mentionInSource('# Log\n', m), isNull, reason: 'gone');
    final added = note.replaceFirst('# Log\n', '# Log\n\nA new line first.\n');
    expect(mentionInSource(added, m), isNull, reason: 'it moved: the index reads it again first');
  });

  test('the link keeps the words as they read', () {
    expect(mentionLink('Duo App', 'Duo App'), '[[Duo App]]');
    expect(mentionLink('Duo App', 'duo app'), '[[Duo App|duo app]]');
    expect(mentionLink('Projects/Duo App', 'Duo App'), '[[Projects/Duo App|Duo App]]');
  });
}
