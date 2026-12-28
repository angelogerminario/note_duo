// The feed: only what the key signed, only for this computer, only from secure addresses.
import 'dart:convert';
import 'dart:io';

import 'package:self_update/self_update.dart';
import 'package:test/test.dart';

import 'support.dart';

Map<String, Object?> _release([Map<String, Object?> changed = const {}]) => {
  'for': UpdateRelease.purpose,
  'target': target,
  'version': '0.2.0',
  'build': newBuild,
  'notes': '- One\n- Two',
  'url': 'https://example.com/note-duo.tar.gz',
  'size': 100,
  'sha256': 'a' * 64,
  ...changed,
};

void main() {
  late TestKey key;
  setUpAll(() async => key = await TestKey.make());

  Future<UpdateRelease> read(List<int> feed, {bool local = false}) =>
      readFeed(feed, publicKey: key.public, target: target, local: local);

  test('a signed feed is read as it was written', () async {
    final release = await read(await key.feed(_release()));
    expect(release.toJson(), _release());
  });

  test('Ed25519 as everyone has it: RFC 8032’s own example', () async {
    String base64Of(String hex) => base64.encode([
      for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
    final publicKey = base64Of('3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c');
    final signature = base64Of(
      '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da'
      '085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00',
    );
    expect(await isSigned([0x72], signature: signature, publicKey: publicKey), isTrue);
    expect(await isSigned([0x73], signature: signature, publicKey: publicKey), isFalse);
  });

  test('refused: changed after signing, another key’s, no signature, a broken one', () async {
    final feed = jsonDecode(utf8.decode(await key.feed(_release()))) as Map<String, Object?>;
    List<int> bytes(Map<String, Object?> changed) => utf8.encode(jsonEncode({...feed, ...changed}));
    final other = jsonEncode(_release({'url': 'https://example.com/other.tar.gz'}));
    await expectLater(read(bytes({'signed': other})), refuses('signature is wrong'));
    final theirs = await TestKey.make();
    await expectLater(read(await theirs.feed(_release())), refuses('signature is wrong'));
    for (final signature in [
      '',
      'nonsense!',
      base64.encode(List.filled(64, 0)),
      base64.encode([1, 2]),
    ]) {
      await expectLater(read(bytes({'signature': signature})), refuses('signature is wrong'));
    }
    await expectLater(read(utf8.encode(jsonEncode(_release()))), refuses('isn’t signed'));
    await expectLater(read(utf8.encode('<html>')), refuses('can’t be read'));
    await expectLater(read([0xff, 0xfe]), refuses('can’t be read'));
    await expectLater(readFeed(await key.feed(_release()), publicKey: '', target: target), refuses('wrong'));
  });

  test('refused though signed: another system’s, http, odd numbers, another kind of text', () async {
    Future<void> refused(Map<String, Object?> changed, String words) async =>
        expectLater(read(await key.feed(_release(changed))), refuses(words));
    await refused({'target': 'linux-arm64'}, 'for linux-arm64');
    await refused({'target': 'mac'}, 'target');
    for (final url in [
      'http://example.com/a', 'ftp://example.com/a', 'file:///etc/passwd', '//example.com/a', 'a', //
      'https://user:word@example.com/a', 'http://127.0.0.1/a',
    ]) {
      await refused({'url': url}, 'secure');
    }
    for (final size in [0, -1, 1.5, '100', null, UpdateRelease.largest + 1]) {
      await refused({'size': size}, 'size');
    }
    await refused({'sha256': 'A' * 64}, 'sha256');
    await refused({'build': '2026'}, 'build');
    await refused({'version': '1.0; rm'}, 'version');
    await refused({'for': 'something else'}, 'not an update feed');
    // What the same key signs for the Mac isn't one.
    await expectLater(read(await key.feed('<?xml version="1.0"?><rss/>')), refuses('can’t be read'));
  });

  test('Android’s feed: the build number is the version code, minutes since 1970', () {
    final apk = File('${tempFolder().path}/note-duo.apk')..writeAsStringSync('an app');
    final text = apkReleaseText(
      apk,
      version: '0.2.0',
      code: DateTime.utc(2026, 1, 2, 3, 4).millisecondsSinceEpoch ~/ 60000,
      notes: '- Faster search',
      url: Uri.parse('https://example.com/note-duo.apk'),
    );
    final release = UpdateRelease.fromJson(jsonDecode(text));
    expect((release.target, release.version, release.build), ('android-arm64', '0.2.0', '202601020304'));
    expect(release.size, 6);
  });

  test('http only for an update being tried, and only from this computer', () {
    expect(mayDownload(Uri.parse('http://localhost:8765/a'), local: true), isTrue);
    expect(mayDownload(Uri.parse('http://localhost:8765/a')), isFalse);
    expect(mayDownload(Uri.parse('http://example.com/a'), local: true), isFalse);
    expect(mayDownload(Uri.parse('http://localhost.example.com/a'), local: true), isFalse);
    expect(redirectedTo(Uri.parse('https://example.com/a'), '/b'), Uri.parse('https://example.com/b'));
    expect(() => redirectedTo(Uri.parse('https://example.com/a'), 'http://example.com/b'), refuses('secure'));
    expect(
      () => redirectedTo(Uri.parse('https://example.com/a'), 'http://localhost/b', local: true),
      refuses('secure'),
    );
  });

  // Sparkle's own tool, which signs the Mac's updates: a text it signed with a key made here is a feed.
  final tool = Platform.environment['SIGN_UPDATE'] ?? '';
  test('signed by Sparkle’s sign_update', skip: tool.isEmpty ? 'SIGN_UPDATE names no tool' : false, () async {
    final folder = tempFolder().path;
    final text = jsonEncode(_release());
    File('$folder/feed.json').writeAsStringSync(text);
    File('$folder/key').writeAsStringSync(base64.encode(await key.seed()));
    final done = Process.runSync(tool, ['--ed-key-file', '$folder/key', '-p', '$folder/feed.json']);
    expect(done.exitCode, 0, reason: '${done.stderr}');
    expect(File('$folder/feed.json').readAsStringSync(), text, reason: 'the file stays as it was');
    final feed = feedText(signed: text, signature: done.stdout as String);
    expect((await read(utf8.encode(feed))).build, newBuild);
  });
}
