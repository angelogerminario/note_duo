// How far a download is: a pack's objects counted from its bytes, however they are cut up and
// packed, without unpacking them.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha1;
import 'package:sync/src/git/git_dart/pack_counter.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

/// A pack of [contents], each packed its own way: levels 0 (stored) to 9, fixed codes, plain
/// Huffman; some as deltas (their base named, or at an offset), whose bytes aren't looked at.
Uint8List packOf(List<List<int>> contents, Random random) {
  final out = BytesBuilder()
    ..add(ascii.encode('PACK'))
    ..add(Uint8List(8)..buffer.asByteData().setUint32(0, 2));
  final head = Uint8List(4)..buffer.asByteData().setUint32(0, contents.length);
  final bytes = BytesBuilder()..add((out.takeBytes()).sublist(0, 8))..add(head);
  for (final content in contents) {
    final type = [1, 2, 3, 4, 6, 7][random.nextInt(6)];
    var size = content.length >> 4;
    bytes.addByte(type << 4 | content.length & 15 | (size > 0 ? 0x80 : 0));
    while (size > 0) {
      bytes.addByte(size & 0x7f | (size > 127 ? 0x80 : 0));
      size >>= 7;
    }
    if (type == 6) bytes.add(random.nextBool() ? [5] : [0x81, 0x80, 3]);
    if (type == 7) bytes.add([for (var i = 0; i < 20; i++) random.nextInt(256)]);
    final strategy = [
      ZLibOption.strategyDefault,
      ZLibOption.strategyFixed,
      ZLibOption.strategyHuffmanOnly,
      ZLibOption.strategyRle,
    ][random.nextInt(4)];
    bytes.add(ZLibEncoder(level: random.nextInt(10), strategy: strategy).convert(content));
  }
  final body = bytes.takeBytes();
  return Uint8List.fromList([...body, ...sha1.convert(body).bytes]);
}

List<int> contentOf(Random random) {
  final length = [0, 1, 40, 700, 9000, 120000][random.nextInt(6)];
  return switch (random.nextInt(3)) {
    0 => [for (var i = 0; i < length; i++) random.nextInt(256)],
    1 => [for (var i = 0; i < length; i++) 97 + (random.nextDouble() * random.nextDouble() * 26).floor()],
    _ => utf8.encode('a note’s line ${random.nextInt(9)}\n' * (length ~/ 18)),
  };
}

/// The pack as an answer has it: pkt-lines, what both have, then side-band 1 among progress.
Uint8List answerOf(Uint8List pack, Random random) {
  final out = BytesBuilder();
  void line(List<int> payload) => out
    ..add(ascii.encode((payload.length + 4).toRadixString(16).padLeft(4, '0')))
    ..add(payload);
  line(ascii.encode('acknowledgments\n'));
  line(ascii.encode('ready\n'));
  out.add(ascii.encode('0001'));
  line(ascii.encode('packfile\n'));
  for (var at = 0; at < pack.length;) {
    if (random.nextInt(4) == 0) line([2, ...ascii.encode('Counting objects: 100%\r')]);
    final end = min(pack.length, at + 1 + random.nextInt(65515));
    line([1, ...pack.sublist(at, end)]);
    at = end;
  }
  out.add(ascii.encode('0000'));
  return out.takeBytes();
}

void feed(PackCounter counter, Uint8List answer, Random random, {int most = 20000}) {
  double before = 0;
  for (var at = 0; at < answer.length;) {
    final end = min(answer.length, at + 1 + random.nextInt(most));
    counter.add(Uint8List.sublistView(answer, at, end));
    final share = counter.fraction ?? before;
    expect(share, greaterThanOrEqualTo(before));
    before = share;
    at = end;
  }
}

void main() {
  test('counts every object, whatever its packing and the pieces', () {
    for (var seed = 0; seed < 60; seed++) {
      final random = Random(seed);
      final pack = packOf([for (var i = 0; i < 1 + random.nextInt(30); i++) contentOf(random)], random);
      final counter = PackCounter();
      feed(counter, answerOf(pack, random), random, most: random.nextBool() ? 20000 : 7);
      expect(counter.fraction, 1, reason: 'seed $seed');
    }
  });

  test('a share in between: half the objects, half done', () {
    final random = Random(3);
    final contents = [for (var i = 0; i < 100; i++) utf8.encode('note $i\n' * 30)];
    final pack = packOf(contents, random);
    final counter = PackCounter()..add(Uint8List.sublistView(pack, 0, pack.length ~/ 2));
    expect(counter.fraction, closeTo(0.5, 0.15), reason: 'a pack without side-bands too');
  });

  test("git's own pack", () async {
    final box = await GitSandbox.create();
    addTearDown(box.cleanup);
    for (var i = 0; i < 12; i++) {
      box.macCommit({
        for (var n = 0; n < 40; n++) 'N$n.md': '# Note $n\n${'some words $i ' * (n * 3)}\n${'shared text\n' * 50}',
      });
    }
    git(['gc', '--aggressive', '--quiet'], box.mac, home: box.root);
    final pack = Directory('${box.mac}/.git/objects/pack')
        .listSync()
        .whereType<File>()
        .firstWhere((f) => f.path.endsWith('.pack'))
        .readAsBytesSync();
    final random = Random(1), counter = PackCounter();
    feed(counter, answerOf(pack, random), random);
    expect(counter.fraction, 1);
  });

  test('an answer without a pack, or one it can’t follow: no share, no error', () {
    final refs = PackCounter()..add(ascii.encode('0032${'a' * 40} refs\n0000'));
    expect((refs.started, refs.fraction), (false, null));

    final broken = packOf([for (var i = 0; i < 20; i++) utf8.encode('note $i\n' * 90)], Random(1));
    broken.fillRange(200, 260, 0xff);
    final counter = PackCounter()..add(broken);
    expect((counter.started, counter.fraction), (true, null));
    expect(PackCounter()..add(ascii.encode('<html>not git</html>')), isNotNull);
  });
}
