// Turning encryption off: every file in the repository is readable again (what GitHub shows), not
// only the ones edited later, whoever wrote the .gitattributes.
import 'dart:io';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import '../git/support/sandbox.dart';
import 'support/devices.dart';

void main() {
  late GitSandbox box;
  final devices = <Device>[];
  final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
  setUp(() async => box = await GitSandbox.create());
  tearDown(() async {
    for (final d in devices) {
      await d.dispose();
    }
    devices.clear();
    await box.cleanup();
  });

  Future<Device> make(String name, {bool withKey = true}) async {
    final d = await device(box, name,
        keys: MemoryVaultKeyStore([if (withKey) record]), filter: withKey ? GitCryptFilter(record.key) : null);
    devices.add(d);
    return d;
  }

  /// The files the remote's branch holds that are encrypted: what a browser on GitHub can't show.
  List<String> encryptedOnTheRemote() {
    final names = git(['ls-tree', '-r', '-z', '--name-only', 'main'], box.remote, home: box.root)
        .split('\u0000')
        .where((n) => n.isNotEmpty);
    return [
      for (final name in names)
        if (GitCrypt.isEncrypted(Uint8List.fromList(gitBytes(['cat-file', 'blob', 'main:$name'], box.remote, home: box.root))))
          name,
    ];
  }

  test('files nobody touched since are uploaded readable too, from any device', () async {
    box.macCommit({
      for (var i = 0; i < 40; i++) 'Folder ${i % 4}/Note $i.md': 'note $i\n',
      'Board.canvas': '{"nodes":[]}',
      '.obsidian/app.json': '{}',
      'Città/Perché.md': 'accents\n',
    });
    final phone = await make('iPhone', withKey: false);
    File(p.join(phone.folder, 'photo.png')).writeAsBytesSync([for (var i = 0; i < 5000; i++) i % 251]);
    await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
    await phone.sync.syncNow();
    expect(encryptedOnTheRemote(), hasLength(44));

    // A device that only downloaded them.
    final ipad = await make('iPad');
    await ipad.sync.turnOffEncryption();
    await ipad.sync.syncNow();
    expect(ipad.problem, isNull);
    expect(ipad.sync.state.isEncrypted, isFalse);
    expect(encryptedOnTheRemote(), isEmpty);
    expect(ipad.read('Folder 3/Note 39.md'), 'note 39\n');

    await phone.sync.syncNow();
    expect(phone.problem, isA<SyncEncryptionLost>());
    await phone.sync.allowUnencrypted();
    expect(phone.problem, isNull);
    expect(phone.read('Folder 1/Note 1.md'), 'note 1\n');
    expect(encryptedOnTheRemote(), isEmpty, reason: 'the other device leaves them readable');
    box.fsck();
  });

  for (final (name, attributes) in [
    ('per kind of file', {'.gitattributes': '*.md filter=git-crypt diff=git-crypt\n*.png binary\n'}),
    ('other spacing and order', {'.gitattributes': '*   diff=git-crypt\tfilter=git-crypt\n.gitattributes !filter\n'}),
    (
      'in a subfolder too',
      {
        '.gitattributes': '"Folder/Other.md" filter=git-crypt diff=git-crypt\n',
        'Folder/.gitattributes': '* filter=git-crypt diff=git-crypt\n.gitattributes !filter !diff\n',
      },
    ),
  ]) {
    test('rules written by hand are turned off too: $name', () async {
      box.macCommit({'Folder/Note.md': 'note\n'});
      final phone = await make('iPhone');
      attributes.forEach(phone.write);
      phone.write('Folder/Other.md', 'other\n');
      phone.write('Folder/Note.md', 'note two\n');
      await phone.sync.syncNow();
      expect(phone.problem, isNull);
      expect(phone.sync.state.isEncrypted, isTrue);
      expect(encryptedOnTheRemote(), containsAll(['Folder/Note.md', 'Folder/Other.md']));

      await phone.sync.turnOffEncryption();
      await phone.sync.syncNow();
      expect(phone.problem, isNull);
      expect(phone.sync.state.isEncrypted, isFalse);
      expect(encryptedOnTheRemote(), isEmpty);
      expect(phone.read('Folder/Other.md'), 'other\n');
    });
  }
}
