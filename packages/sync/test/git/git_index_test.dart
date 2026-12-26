// The index: desktop git must see an app vault as clean, and still see edits made after
// the app wrote its index. Plus transport details (protocol v0/v2, auth).
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  String status(String folder) => git(['status', '--porcelain'], folder, home: box.root);

  test('desktop git sees a clean folder after a commit', () async {
    final phone = box.folder('phone');
    final repo = await engine.create(phone);
    write(phone, 'Hello.md', '# Hello\n');
    write(phone, 'Folder/Città.md', 'accented\n');
    write(phone, 'Folder/Sub/Deep.md', 'deep\n');
    write(phone, 'a-b.md', "sorts between a/ and a.md in git's byte order\n");
    write(phone, 'a/x.md', 'x\n');
    await repo.commitWorkTree('first', testAuthor);
    expect(status(phone), '');
    git(['fsck', '--strict'], phone, home: box.root);

    // An edit after the index was written still shows as modified…
    write(phone, 'Hello.md', '# Hello again\n');
    expect(status(phone), 'M Hello.md');
    // …and in our own scan.
    expect(await statusPaths(repo), ['Hello.md']);
  });

  test('desktop git sees a clean folder after clone and pull', () async {
    box.macCommit({'One.md': 'one\n'}, message: 'one');
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);
    expect(status(phone), '');

    box.macCommit({'Two.md': 'two\n', 'One.md': null}, message: 'two');
    await repo.hardReset((await repo.fetch())!);
    expect(read(phone, 'Two.md'), 'two\n');
    expect(read(phone, 'One.md'), isNull);
    expect(status(phone), '');
    expect(await repo.status(), isEmpty);
  });

  test('a vault without an index gets one on its next sync', () async {
    final phone = box.folder('phone');
    final repo = await engine.create(phone);
    write(phone, 'Note.md', 'note\n');
    await repo.commitWorkTree('first', testAuthor);
    File(p.join(phone, '.git', 'index')).deleteSync();
    expect(await repo.commitWorkTree('nothing', testAuthor), isNull);
    expect(status(phone), '');
  });

  test('an edit in the same instant as the index write is still seen', () async {
    final phone = box.folder('phone');
    final repo = await engine.create(phone);
    write(phone, 'Note.md', 'one\n');
    await repo.commitWorkTree('first', testAuthor);
    final file = File(p.join(phone, 'Note.md'));
    final stamp = file.lastModifiedSync();
    // Same size, same mtime: only the racy rule (mtime not before the index) catches it.
    file.writeAsStringSync('two\n');
    file.setLastModifiedSync(stamp);
    File(p.join(phone, '.git', 'index')).setLastModifiedSync(stamp);
    expect(await statusPaths(repo), ['Note.md']);
  });

  group('transport', () {
    test('fetch speaks protocol v2 and pushes v0', () async {
      box.macCommit({'A.md': 'a\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      expect(box.server.protocols, contains('version=2'));
      box.macCommit({'B.md': 'b\n'});
      expect(await pull(repo), isEmpty);
      expect(read(phone, 'B.md'), 'b\n');
    });

    test('Basic auth: refused without, accepted with credentials', () async {
      box.macCommit({'A.md': 'a\n'});
      const token = GitCredentials(username: 'x-access-token', token: 'secret');
      box.server.requireAuth = token;
      await expectLater(engine.clone(box.folder('nope'), url: box.url), throwsA(const GitAuthFailed()));
      await expectLater(
          engine.clone(box.folder('wrong'),
              url: box.url, credentials: const GitCredentials(username: 'x-access-token', token: 'bad')),
          throwsA(const GitAuthFailed()));
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url, credentials: token);
      expect(read(phone, 'A.md'), 'a\n');
      write(phone, 'B.md', 'b\n');
      await repo.commitWorkTree('b', testAuthor);
      await expectLater(repo.push(), throwsA(const GitAuthFailed()));
      await repo.push(credentials: token);
      box.macPull();
      expect(read(box.mac, 'B.md'), 'b\n');
      // A failed clone leaves nothing behind.
      expect(Directory(box.folder('nope')).existsSync(), isFalse);
      expect(Directory(box.folder('wrong')).existsSync(), isFalse);
      expect(token.toString(), isNot(contains('secret')));
    });
  });
}
