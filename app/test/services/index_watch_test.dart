import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/index_watch.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

// What follows the index: asked again after each change, given again only when it changed.

void main() {
  test('an answer that stays the same is not given again', () async {
    final index = InlineIndexRunner.inMemory();
    var asked = 0;
    final tags = StreamProvider<List<TagCount>>((ref) {
      return watchIndex(ref, index, (index) {
        asked++;
        return index.allTags();
      }, const []);
    });
    final container = ProviderContainer();
    final given = <List<TagCount>>[];
    container.listen(tags, (_, now) => given.add(now.requireValue));

    Future<void> note(String text) async {
      await index.indexNote(VaultPath('Day.md'), DateTime(2026, 12, 24), text);
      await pumpEventQueue();
    }

    await pumpEventQueue();
    expect(given, [isEmpty]);
    await note('#one');
    expect(given.last, const [TagCount('one', 1)]);
    final before = asked;
    await note('#one and more words');
    expect(asked, greaterThan(before));
    expect(given, hasLength(2));
    await note('#two');
    expect(given.last, const [TagCount('two', 1)]);
    container.dispose();
    await index.close();
  });
}
