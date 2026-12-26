import 'package:sync/sync.dart';
import 'package:test/test.dart';

const same = TextChangeKind.same, added = TextChangeKind.added, removed = TextChangeKind.removed;

List<ChangePiece> onlyLine(String before, String after) =>
    TextChanges.between(before, after).lines.single.pieces;

/// One version put together again from the lines.
String version(TextChanges changes, {required bool after}) => [
  for (final line in changes.lines)
    if (line.side(after: after) case final side?)
      '${after ? side.after : side.before}${side.pieces.map((p) => p.text).join()}\n',
].join();

void main() {
  test('the words that changed inside a line; a time or a contraction is one word', () {
    expect(onlyLine('Meet at 9:30, platform 4.', 'Meet at 10:15, platform 2.'), const [
      ChangePiece(same, 'Meet at '),
      ChangePiece(removed, '9:30'),
      ChangePiece(added, '10:15'),
      ChangePiece(same, ', platform '),
      ChangePiece(removed, '4'),
      ChangePiece(added, '2'),
      ChangePiece(same, '.'),
    ]);
    expect(onlyLine('I don’t know it', 'I do know it'), contains(const ChangePiece(removed, 'don’t')));
    expect(
      onlyLine('Book the hotel', 'Book the hotel (two nights)').last,
      const ChangePiece(added, ' (two nights)'),
    );
  });

  test('neighbouring changed words are one change', () {
    expect(onlyLine('we take the red bus there today', 'we take the slow train there today'), const [
      ChangePiece(same, 'we take the '),
      ChangePiece(removed, 'red bus'),
      ChangePiece(added, 'slow train'),
      ChangePiece(same, ' there today'),
    ]);
  });

  test('Chinese goes letter by letter', () {
    final pieces = onlyLine('我们九点见面', '我们十点见面');
    expect(pieces, const [
      ChangePiece(same, '我们'),
      ChangePiece(removed, '九'),
      ChangePiece(added, '十'),
      ChangePiece(same, '点见面'),
    ]);
  });

  test('a line alike is edited, another is removed and added; markers apart from the words', () {
    final changes = TextChanges.between(
      '# Trip\n- [ ] Book the hotel\nPack light\n',
      '## Trip\n- [x] Book the hotel\nBuy sunscreen\n',
    );
    expect(changes.lines.map((l) => l.kind), [
      TextChangeKind.edited,
      TextChangeKind.edited,
      TextChangeKind.removed,
      TextChangeKind.added,
    ]);
    expect((changes.lines[0].before, changes.lines[0].after), ('# ', '## '));
    expect(changes.lines[1].markerChanged, isTrue);
    expect((changes.lines[1].before, changes.lines[1].after), ('- [ ] ', '- [x] '));
    expect((changes.added, changes.removed), (2, 2));
  });

  test('pairs keep their order, and a line put in between is added whole', () {
    final changes = TextChanges.between(
      'one two three\nfour five six\n',
      'one two 3\nnew line here\nfour five 6\n',
    );
    expect(changes.lines.map((l) => l.kind), [TextChangeKind.edited, added, TextChangeKind.edited]);
  });

  test('both versions can be read back from the lines', () {
    const texts = [
      '',
      'a\n',
      '\n\n',
      '# T\n\n> quote it\n1. first\n2. second\n\tindented\n',
      '# T\n\n> quote that\n1. first one\n- [ ] do\n\tindented more\nend\n',
      '  - deep 🎉 item\n---\n```\n# code\n```\n',
    ];
    for (final before in texts) {
      for (final after in texts) {
        final changes = TextChanges.between(before, after);
        expect(version(changes, after: false), before);
        expect(version(changes, after: true), after);
        expect(changes.isEmpty, before == after);
      }
    }
  });

  test('only line breaks differ: nothing to show', () {
    expect(TextChanges.between('a\r\nb', 'a\nb\n').isEmpty, isTrue);
  });

  test('a big text replaced by another is quick', () {
    String big(String word) => [for (var i = 0; i < 4000; i++) '$word$i and $word${i * 7}\n'].join();
    final watch = Stopwatch()..start();
    final changes = TextChanges.between(big('a'), big('b'));
    expect(changes.lines, hasLength(8000));
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
  });

  group('a conflict resolved', () {
    final blocks = TextMerge.blocks('a\nm1\nb\nm2', 'a\nt1\nb\nt2\n');
    test('one version chosen everywhere is that version, byte for byte', () {
      expect(resolvedText(blocks, (_) => ConflictKeep.mine), 'a\nm1\nb\nm2');
      expect(resolvedText(blocks, (_) => ConflictKeep.theirs), 'a\nt1\nb\nt2\n');
      const windows = 'x\r\nmine\r\n', other = 'x\r\ntheirs\r\nmore\r\n';
      final crlf = TextMerge.blocks(windows, other);
      expect(resolvedText(crlf, (_) => ConflictKeep.mine), windows);
      expect(resolvedText(crlf, (_) => ConflictKeep.theirs), other);
      expect(resolvedText(crlf, (_) => ConflictKeep.both), 'x\r\nmine\r\ntheirs\r\nmore\r\n');
    });
    test('both: mine, then theirs on its own line; a place at a time', () {
      expect(resolvedText(blocks, (_) => ConflictKeep.both), 'a\nm1\nt1\nb\nm2\nt2\n');
      expect(resolvedText(blocks, (i) => i == 1 ? ConflictKeep.theirs : ConflictKeep.mine), 'a\nt1\nb\nm2');
    });
    test('both where one has nothing adds no empty line', () {
      final gone = TextMerge.blocks('a\nmine', 'a\n');
      expect(resolvedText(gone, (_) => ConflictKeep.both), 'a\nmine');
    });
  });
}
