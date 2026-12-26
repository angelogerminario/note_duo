// The filter with the real git-crypt format, plus interop with the real `git-crypt` binary
// on the "Mac" (skipped when it isn't installed).
import 'dart:convert';
import 'dart:io';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/src/git/git_dart/git_rules.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

const attributes = '* filter=git-crypt diff=git-crypt\n.gitattributes !filter !diff\n.gitignore !filter !diff\n';

void main() {
  late GitSandbox box;
  final key = GitCryptKey.generate();
  final filter = GitCryptFilter(key);
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  bool encryptedOnMac(String path) => GitCrypt.isEncrypted(File(p.join(box.mac, path)).readAsBytesSync());

  /// The Mac unlocks its clone with the real git-crypt and our key file.
  void macUnlock(GitCryptKey key) {
    final file = p.join(box.root, 'key.bin');
    File(file).writeAsBytesSync(key.keyFile);
    box.macGit(['crypt', 'unlock', file]);
  }

  Future<GitBackend> encryptedPhone(String name) async {
    final repo = await box.phone(name);
    await repo.setFilter(filter);
    write(box.folder(name), '.gitattributes', attributes);
    return repo;
  }

  test('empty folders travel as .gitkeep', () async {
    final phone = box.folder('phone');
    final repo = await box.phone('phone');
    write(phone, 'Note.md', 'hi\n');
    Directory(p.join(phone, 'Projects/Empty')).createSync(recursive: true);
    write(phone, 'Ideas/.DS_Store', 'x');
    await repo.commitWorkTree('first', testAuthor);
    await repo.push();
    // Nothing was written on the phone; the scan stays clean.
    expect(File(p.join(phone, 'Projects/Empty/.gitkeep')).existsSync(), isFalse);
    expect(await repo.status(), isEmpty);

    box.cloneMac();
    expect(read(box.mac, 'Projects/Empty/.gitkeep'), '');
    expect(read(box.mac, 'Ideas/.gitkeep'), '');
    expect(read(box.mac, 'Projects/.gitkeep'), isNull);

    // A note lands in the folder: the placeholder goes away.
    write(phone, 'Projects/Empty/First.md', 'first\n');
    await repo.commitWorkTree('note', testAuthor);
    await repo.push();
    box.macPull();
    expect(read(box.mac, 'Projects/Empty/First.md'), 'first\n');
    expect(read(box.mac, 'Projects/Empty/.gitkeep'), isNull);

    // A folder made on the Mac appears on the phone; deleting it there removes it here.
    box.macCommit({'FromMac/.gitkeep': ''});
    await pull(repo);
    expect(Directory(p.join(phone, 'FromMac')).existsSync(), isTrue);
    expect(await repo.status(), isEmpty);
    box.macCommit({'FromMac/.gitkeep': null});
    await pull(repo);
    expect(Directory(p.join(phone, 'FromMac')).existsSync(), isFalse);

    // Deleting an empty folder on the phone deletes it on the Mac.
    Directory(p.join(phone, 'Ideas')).deleteSync(recursive: true);
    await repo.commitWorkTree('rm', testAuthor);
    await repo.push();
    box.macPull();
    expect(Directory(p.join(box.mac, 'Ideas')).existsSync(), isFalse);
    box.fsck();
    expect(git(['status', '--porcelain'], phone, home: box.root), '');
  });

  test('filtered blobs are stored encrypted and checked out decrypted', () async {
    final phone = box.folder('phone');
    final repo = await encryptedPhone('phone');
    write(phone, 'Secret.md', 'top secret\n');
    Directory(p.join(phone, 'Empty')).createSync();
    await repo.commitWorkTree('first', testAuthor);
    expect(await repo.status(), isEmpty);
    await repo.push();

    // Desktop git without the key sees the stored form.
    box.cloneMac();
    expect(encryptedOnMac('Secret.md'), isTrue);
    expect(read(box.mac, '.gitattributes'), attributes);
    expect(encryptedOnMac('Empty/.gitkeep'), isTrue);

    // A second phone with the key gets plaintext, history included.
    final other = box.folder('other');
    final clone = await engine.clone(other, url: box.url, filter: filter);
    expect(read(other, 'Secret.md'), 'top secret\n');
    expect(await clone.status(), isEmpty);
    final version = (await clone.versions('Secret.md')).first;
    expect(utf8.decode(await clone.blob(version.blob)), 'top secret\n');
    expect(GitCrypt.isEncrypted(await clone.storedBlob(version.blob)), isTrue);
    expect(utf8.decode((await clone.committedContent('Secret.md'))!), 'top secret\n');
    expect(await clone.filterIdentity(), 'git-crypt:${key.fingerprint}');
  });

  test('a clone without the key stops before writing files', () async {
    final repo = await encryptedPhone('phone');
    write(box.folder('phone'), 'Secret.md', 'top secret\n');
    await repo.commitWorkTree('first', testAuthor);
    await repo.push();

    final other = box.folder('other');
    await expectLater(engine.clone(other, url: box.url), throwsA(const GitFilterUnavailable('git-crypt')));
    expect(read(other, 'Secret.md'), isNull);
    final reopened = await engine.open(other);
    expect(await reopened.needsCloneCheckout(), isTrue);
    final samples = await reopened.storedSamples(limit: 5);
    expect(samples, isNotEmpty);
    expect(samples.every(GitCrypt.isEncrypted), isTrue);
    expect(await reopened.committedAttributes(), attributes);
    // A wrong key is refused (HMAC check) before the encrypted files are written.
    await reopened.setFilter(GitCryptFilter(GitCryptKey.generate()));
    await expectLater(reopened.finishClone(), throwsA(isA<GitFilterFailed>()));
    expect(read(other, 'Secret.md'), isNull);
    await reopened.setFilter(filter);
    await reopened.finishClone();
    expect(read(other, 'Secret.md'), 'top secret\n');
    expect(await reopened.needsCloneCheckout(), isFalse);
    // And without the key, nothing can be committed.
    await reopened.setFilter(null);
    write(other, 'Secret.md', 'changed\n');
    await expectLater(reopened.status(), throwsA(const GitFilterUnavailable('git-crypt')));
  });

  test('turning on encryption re-encrypts everything on the next commit', () async {
    box.macCommit({'Old.md': 'old\n', 'Notes/Two.md': 'two\n'});
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);
    await repo.setFilter(filter);
    write(phone, '.gitattributes', attributes);
    final commit = (await repo.commitWorkTree('encrypt', testAuthor))!;
    expect(commit.changes.map((c) => c.path).toSet(), {'.gitattributes', 'Old.md', 'Notes/Two.md'});
    expect(await repo.status(), isEmpty);
    expect(read(phone, 'Old.md'), 'old\n');
    await repo.push();
    box.macPull();
    expect(encryptedOnMac('Old.md'), isTrue);
  });

  test('encrypted branches merge on plaintext', () async {
    final a = box.folder('a'), b = box.folder('b');
    final repoA = await encryptedPhone('a');
    write(a, 'Note.md', 'one\ntwo\nthree\n');
    await repoA.commitWorkTree('first', testAuthor);
    await repoA.push();
    final repoB = await engine.clone(b, url: box.url, filter: filter);
    write(b, 'Note.md', 'one\ntwo\nTHREE\n');
    await repoB.commitWorkTree('b', testAuthor);
    await repoB.push();
    write(a, 'Note.md', 'ONE\ntwo\nthree\n');
    await repoA.commitWorkTree('a', testAuthor);
    expect(await pull(repoA), isEmpty);
    expect(read(a, 'Note.md'), 'ONE\ntwo\nTHREE\n');
    expect(await repoA.status(), isEmpty);
    await repoA.push();
    await pull(repoB);
    expect(read(b, 'Note.md'), 'ONE\ntwo\nTHREE\n');
  });

  test('attribute patterns: nested files, info/attributes wins', () {
    final folder = box.folder('rules');
    final gitDir = p.join(folder, '.git');
    write(folder, '.gitattributes', '$attributes*.png -filter\nprivate/** filter=git-crypt\nfolder/ filter=x\n');
    write(folder, 'Sub/.gitattributes', 'plain.md !filter\n');
    final rules = GitRules(folder, gitDir);
    expect(rules.filterName('Note.md'), 'git-crypt');
    expect(rules.filterName('.gitattributes'), isNull);
    expect(rules.filterName('A/.gitignore'), isNull);
    expect(rules.filterName('img.png'), isNull);
    expect(rules.filterName('private/x.png'), 'git-crypt');
    expect(rules.filterName('Sub/plain.md'), isNull);
    expect(rules.filterName('Other/plain.md'), 'git-crypt');
    expect(rules.filterName('folder/file'), 'git-crypt'); // `folder/` matches nothing
    write(gitDir, 'info/attributes', 'Sub/plain.md filter=git-crypt\n');
    rules.reload();
    expect(rules.filterName('Sub/plain.md'), 'git-crypt');
    expect(GitRules.filterNames('# x\n* filter=git-crypt diff=git-crypt\n*.big filter=lfs\n'), {'git-crypt', 'lfs'});
  });

  test('a .gitattributes added to a folder encrypts that folder', () async {
    final phone = box.folder('phone');
    final repo = await box.phone('phone');
    await repo.setFilter(filter);
    write(phone, 'Plain.md', 'plain\n');
    write(phone, 'Private/Diary.md', 'dear diary\n');
    await repo.commitWorkTree('plain', testAuthor);
    write(phone, 'Private/.gitattributes', '* filter=git-crypt\n.gitattributes !filter\n');
    expect((await statusPaths(repo)).toSet(), {'Private/.gitattributes', 'Private/Diary.md'});
    await repo.commitWorkTree('encrypt Private', testAuthor);
    expect(await repo.status(), isEmpty);
    await repo.push();
    box.cloneMac();
    expect(encryptedOnMac('Private/Diary.md'), isTrue);
    expect(encryptedOnMac('Plain.md'), isFalse);
  });

  test('the .gitattributes block', () {
    final added = GitCryptFilter.attributesAdding('*.png filter=lfs\n');
    expect(added, startsWith('*.png filter=lfs\n\n# Note Duo'));
    expect(GitCryptFilter.mentionsGitCrypt(added), isTrue);
    expect(GitCryptFilter.attributesAdding(added), added);
    expect(GitCryptFilter.attributesRemovingFrom(added), '*.png filter=lfs\n');
    expect(GitCryptFilter.attributesRemovingFrom(GitCryptFilter.attributesAdding(null)), isNull);
    expect(GitCryptFilter.mentionsGitCrypt('# * filter=git-crypt\n'), isFalse);
    expect(GitCryptFilter.mentionsGitCrypt(null), isFalse);
    expect(GitCryptFilter.mentionsGitCrypt('*\tfilter=git-crypt\r\n'), isTrue, reason: 'tabs, as git takes them');
  });

  test('rules others wrote for git-crypt go too, the rest of the file stays', () {
    expect(
      GitCryptFilter.attributesRemovingFrom('# keep\n'
          '*.md   filter=git-crypt\tdiff=git-crypt\n'
          '"My Notes/*" filter=git-crypt\n'
          '[attr]secret filter=git-crypt diff=git-crypt\n'
          '*.csv text filter=git-crypt diff=git-crypt eol=lf\n'
          '*.png filter=lfs diff=lfs\n'
          '*.key filter=git-crypt-other\n'),
      '# keep\n*.csv text eol=lf\n*.png filter=lfs diff=lfs\n*.key filter=git-crypt-other\n',
    );
    expect(GitCryptFilter.attributesRemovingFrom('* filter=git-crypt diff=git-crypt\n'), isNull);
  });

  test('PDFs are left out of the block; a vault encrypted before can leave them out', () {
    final added = GitCryptFilter.attributesAdding(null);
    expect(added, contains('\n*.pdf !filter !diff\n'));
    expect(GitCryptFilter.encryptsPdfs(added), isFalse);
    expect(GitCryptFilter.encryptsPdfs(attributes), isTrue, reason: 'the block before PDFs were left out');
    expect(GitCryptFilter.encryptsPdfs('*.md filter=lfs\n'), isFalse, reason: 'nothing encrypted');
    expect(GitCryptFilter.encryptsPdfs('$attributes*.PDF -filter\n'), isFalse);
    final plain = GitCryptFilter.attributesKeepingPdfsPlain(attributes);
    expect(plain, '$attributes*.pdf !filter !diff\n*.PDF !filter !diff\n');
    expect(GitCryptFilter.encryptsPdfs(plain), isFalse);
    expect(GitCryptFilter.attributesKeepingPdfsPlain(plain), plain);
    expect(GitCryptFilter.attributesRemovingFrom(plain), isNull, reason: 'the lines are the block’s');
  });

  test('a PDF goes into git unencrypted, a note encrypted', () async {
    final phone = box.folder('phone');
    final repo = await box.phone('phone');
    await repo.setFilter(filter);
    write(phone, '.gitattributes', GitCryptFilter.attributesAdding(null));
    write(phone, 'Note.md', 'secret\n');
    write(phone, 'Papers/Lecture.pdf', '%PDF-1.7 not secret\n');
    await repo.commitWorkTree('first', testAuthor);
    await repo.push();
    box.cloneMac();
    expect(encryptedOnMac('Note.md'), isTrue);
    expect(encryptedOnMac('Papers/Lecture.pdf'), isFalse);
    expect(read(box.mac, 'Papers/Lecture.pdf'), '%PDF-1.7 not secret\n');
  });

  group('real git-crypt on the Mac', skip: hasGitCrypt ? null : 'git-crypt is not installed', () {
    test('reads what the phone encrypted, byte for byte', () async {
      final phone = box.folder('phone');
      final repo = await encryptedPhone('phone');
      write(phone, 'Secret.md', 'top secret\n');
      write(phone, 'Città/Ünïcode.md', 'ünïcödé ✓\n');
      write(phone, 'Empty.md', '');
      await repo.commitWorkTree('first', testAuthor);
      await repo.push();
      box.cloneMac();
      macUnlock(key);
      expect(read(box.mac, 'Secret.md'), 'top secret\n');
      expect(read(box.mac, 'Città/Ünïcode.md'), 'ünïcödé ✓\n');
      expect(read(box.mac, 'Empty.md'), '');
      // git-crypt's clean of the plaintext gives the very blobs we stored.
      expect(box.macGit(['status', '--porcelain']), '');
      expect(box.macGit(['hash-object', 'Secret.md']), box.macGit(['rev-parse', 'HEAD:Secret.md']));
    });

    test('the phone reads what git-crypt encrypted', () async {
      box.macCommit({'.gitattributes': attributes, 'Plain.md': 'before\n'});
      macUnlock(key);
      box.macCommit({'Secret.md': 'from the Mac\n', 'Plain.md': 'after\n'});
      // Stored encrypted by the real git-crypt.
      expect(GitCrypt.isEncrypted(gitBytes(['cat-file', 'blob', 'HEAD:Secret.md'], box.mac, home: box.root)), isTrue);
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url, filter: filter);
      expect(read(phone, 'Secret.md'), 'from the Mac\n');
      expect(read(phone, 'Plain.md'), 'after\n');
      expect(await repo.status(), isEmpty);
    });
  });
}
