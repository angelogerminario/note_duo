import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

// A small file the app keeps in the vault, when it can't be written: said once, kept, tried again.
// And the words of it.

void main() {
  late ProviderContainer container;
  late OpenDocuments documents;
  late KeptSave saves;
  final said = <String>[];
  final written = <String>[];
  var full = true;

  Future<void> save(String text) => saves.save(() async {
    if (full) throw const VaultIoError('No space left on device');
    written.add(text);
  });

  setUp(() {
    said.clear();
    written.clear();
    full = true;
    container = ProviderContainer(
      overrides: [errorLogProvider.overrideWith((ref) async => throw StateError('no log'))],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    container.listen(saveProblemsProvider, (_, next) => said.add(next!.words));
    documents = OpenDocuments();
    saves = KeptSave(documents, container.read(saveProblemsProvider.notifier), 'the pins');
  });

  test('said once however often it fails; the last one is written with the open notes', () async {
    await save('one');
    await save('two');
    await documents.saveAll();
    expect(said, ['Couldn’t save the pins: the disk is full']);
    full = false;
    await documents.saveAll();
    expect(written, ['two']);
    await documents.saveAll();
    expect(written, ['two'], reason: 'nothing waits any more');
  });

  test('said again when it fails after a save that worked', () async {
    await save('one');
    full = false;
    await save('two');
    full = true;
    await save('three');
    expect(said, hasLength(2));
    expect(written, ['two']);
  });

  test('the words: why only when there are plain ones', () {
    String words(Object error) => SaveProblem('this note', error).words;
    expect(words(const VaultIoError('errno 5')), 'Couldn’t save this note');
    expect(words(const VaultAccessDenied('A.md')), 'Couldn’t save this note: the folder can’t be changed');
  });
}
