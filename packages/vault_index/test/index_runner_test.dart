import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

// The worker isolate: every typed call crosses, errors come back, writes are announced.

void main() {
  late IsolateIndexRunner runner;
  setUp(() async => runner = await IsolateIndexRunner.spawn());
  tearDown(() => runner.close());

  test('every typed call crosses to the worker', () async {
    final t = DateTime.fromMicrosecondsSinceEpoch(1795000000000000);
    await runner.indexNote(p('Old.md'), t, '# Old\n- [ ] task #x\nSee [[A]], Old.');
    expect(await runner.indexNotes([(p('A.md'), t, 'Links [[Old]]; Old here.'), (p('B.md'), t, 'old')]),
        [p('A.md'), p('B.md')]);
    await runner.upsertFile(p('pic.png'), VaultItemKind.image, t);
    expect(await runner.modifiedDate(p('pic.png')), t);
    expect((await runner.stamps()).keys, hasLength(4));
    expect(await runner.allIndexedPaths(), hasLength(4));
    expect((await runner.note(p('Old.md')))?.title, 'Old');
    expect(await runner.recentNotes(10), hasLength(3));
    expect(await runner.resolve('old', from: p('A.md')), p('Old.md'));
    expect(await runner.unresolved({'old', 'A', 'Gone', 'pic.png'}, from: p('A.md')), {'Gone'});
    expect((await runner.quickSwitcher('ol')).first.path, p('Old.md'));
    expect((await runner.backlinks(p('Old.md'))).single.source, p('A.md'));
    expect(await runner.outgoingLinks(p('Old.md')), hasLength(1));
    expect(await runner.unlinkedMentions(p('Old.md')), hasLength(1)); // B.md
    expect((await runner.renamePlan(p('Old.md'), p('New.md'))).single.replacement, 'New');
    expect(await runner.allTags(), [const TagCount('x', 1)]);
    expect(await runner.notesWithTag('x'), hasLength(1));
    expect(await runner.tasks(), hasLength(1));
    expect(await runner.search('old'), hasLength(3));
    await runner.move(p('Old.md'), p('New.md'));
    await runner.remove(p('New.md'));
    expect(await runner.note(p('New.md')), isNull);
  });

  test('errors come back as errors', () async {
    await expectLater(runner.run<void>((_) => throw StateError('boom')), throwsStateError);
    // A result that can't cross isolates.
    await expectLater(runner.run((_) => ReceivePort()), throwsA(isA<RemoteError>()));
    // A body capturing something that can't cross.
    final port = ReceivePort();
    addTearDown(port.close);
    await expectLater(runner.run((_) => port.hashCode), throwsArgumentError);
    // Still working afterwards.
    expect(await runner.allIndexedPaths(), isEmpty);
  });

  test('writes are announced, reads are not', () async {
    var events = 0;
    final sub = runner.changes.listen((_) => events++);
    await runner.allIndexedPaths();
    await runner.indexNote(p('A.md'), DateTime(2026), 'a');
    await runner.search('a');
    await Future<void>.delayed(Duration.zero);
    expect(events, 1);
    await sub.cancel();
  });

  test('close waits for the calls before it; later calls fail', () async {
    final pending = runner.indexNote(p('A.md'), DateTime(2026), 'a');
    final closed = runner.close();
    await pending;
    await closed;
    await expectLater(runner.allIndexedPaths(), throwsStateError);
  });

  test('a file from a newer app or not a database is started over', () async {
    final dir = Directory.systemTemp.createTempSync('vault_index_runner_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/index.sqlite';
    sqlite3.open(path)
      ..userVersion = 99
      ..close();
    final fresh = await IsolateIndexRunner.spawn(databasePath: path);
    await fresh.indexNote(p('A.md'), DateTime(2026), 'kept');
    await fresh.close();

    final reopened = await IsolateIndexRunner.spawn(databasePath: path);
    expect(await reopened.allIndexedPaths(), [p('A.md')]);
    await reopened.close();

    File(path).writeAsStringSync('not a database, just some text that is long enough to have a header');
    for (final s in ['-wal', '-shm']) {
      if (File('$path$s').existsSync()) File('$path$s').deleteSync();
    }
    final reset = await IsolateIndexRunner.spawn(databasePath: path);
    expect(await reset.allIndexedPaths(), isEmpty);
    await reset.close();

    expect(() => NoteIndex.open(path)..close(), returnsNormally);
    sqlite3.open(path)
      ..userVersion = 99
      ..close();
    expect(() => NoteIndex.open(path), throwsA(isA<IndexSchemaTooNew>()));
  });
}
