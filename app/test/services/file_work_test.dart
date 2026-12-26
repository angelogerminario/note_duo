// An open document's reads and writes, one at a time, and its save after the last edit. A vault in memory.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/file_work.dart';
import 'package:vault/vault.dart';

final _path = VaultPath('Note.md');

void main() {
  FileWork work({Future<void> Function()? save}) => FileWork(
    Vault(MemoryFileSystem()),
    delay: const Duration(milliseconds: 600),
    save: save ?? () async {},
  );

  testWidgets('it saves once, a moment after the last edit', (tester) async {
    var saves = 0;
    final file = work(save: () async => saves++)..saveSoon();
    await tester.pump(const Duration(milliseconds: 400));
    file.saveSoon();
    await tester.pump(const Duration(milliseconds: 400));
    expect(saves, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(saves, 1);

    file
      ..saveSoon()
      ..dontSave();
    await tester.pump(const Duration(seconds: 1));
    expect(saves, 1);
  });

  test('work goes one at a time, in order, past one that fails', () async {
    final file = work(), log = <String>[], gate = Completer<void>();
    final first = file.queue(() async {
      await gate.future;
      log.add('first');
      throw StateError('no');
    });
    final second = file.queue(() async => log.add('second'));
    final failed = expectLater(first, throwsStateError);
    await Future<void>.delayed(Duration.zero);
    expect(log, isEmpty);
    gate.complete();
    await failed;
    await second;
    expect(log, ['first', 'second']);
  });

  test('a missing file reads as nothing; another version is kept beside the file', () async {
    final file = work();
    await file.vault.writeText(_path, 'mine');
    expect(await file.read(VaultPath('Gone.md')), isNull);
    await file.keepCopy(_path, 'theirs');
    expect(await file.read(_path), 'mine');
    final names = [for (final item in await file.vault.allItems()) item.path];
    final copy = names.singleWhere((p) => p != _path);
    expect(copy.value, contains(FileWork.elsewhere));
    expect(await file.read(copy), 'theirs');
  });
}
