import 'dart:math';

import 'package:obsidian_md/obsidian_md.dart' show TextEdit;
import 'package:sync/sync.dart';
import 'package:test/test.dart';

TextMergeResult merge(String base, String ours, String theirs, {MergeSide prefer = MergeSide.ours}) =>
    TextMerge.merge(base: base, ours: ours, theirs: theirs, prefer: prefer);

String applyEdits(String text, List<TextEdit> edits) {
  for (final edit in edits.reversed) {
    text = text.replaceRange(edit.range.start, edit.range.end, edit.replacement);
  }
  return text;
}

void main() {
  group('merge', () {
    test('edits in different paragraphs merge', () {
      const base = 'Para one.\n\nPara two.\n\nPara five.\n';
      const ours = 'Para one, edited.\n\nPara two.\n\nPara five.\n';
      const theirs = 'Para one.\n\nPara two.\n\nPara five, also edited.\n';
      final r = merge(base, ours, theirs);
      expect(r.isClean, isTrue);
      expect(r.text, 'Para one, edited.\n\nPara two.\n\nPara five, also edited.\n');
    });

    test('edits in one paragraph merge by word', () {
      const base = 'Fix the tpyo here and add more at the end.';
      const ours = 'Fix the typo here and add more at the end.';
      const theirs = 'Fix the tpyo here and add more at the end. Another sentence.';
      final r = merge(base, ours, theirs);
      expect(r.isClean, isTrue);
      expect(r.text, 'Fix the typo here and add more at the end. Another sentence.');
    });

    test('the same words conflict and ours is preferred', () {
      const base = 'Meeting at 10.';
      final r = merge(base, 'Meeting at 11.', 'Meeting at 12.');
      expect(r.text, 'Meeting at 11.');
      expect(r.conflicts, hasLength(1));
      expect(r.conflicts[0].ours, '11');
      expect(r.conflicts[0].theirs, '12');
      expect(r.conflicts[0].base, '10');
      expect(r.conflicts[0].range.of(r.text), '11');
      final theirsWins = merge(base, 'Meeting at 11.', 'Meeting at 12.', prefer: MergeSide.theirs);
      expect(theirsWins.text, 'Meeting at 12.');
      expect(theirsWins.conflicts.single.range.of(theirsWins.text), '12');
    });

    test("identical changes don't conflict", () {
      final r = merge('a b c', 'a x c', 'a x c');
      expect(r.isClean && r.text == 'a x c', isTrue);
      final both = merge('a b c d', 'a X c d!', 'a X c d');
      expect(both.isClean && both.text == 'a X c d!', isTrue);
    });

    test('an insertion next to a replacement merges', () {
      // Ours inserts a word before "world"; theirs replaces "world".
      final r = merge('hello world', 'hello big world', 'hello earth');
      expect(r.isClean, isTrue);
      expect(r.text, 'hello big earth');
    });

    test('deletions merge', () {
      const base = 'one\ntwo\nthree\nfour\n';
      final r = merge(base, 'one\nthree\nfour\n', 'one\ntwo\nthree\nfour\nfive\n');
      expect(r.isClean, isTrue);
      expect(r.text, 'one\nthree\nfour\nfive\n');
    });

    test('emoji and accents keep UTF-16 ranges', () {
      const base = 'Città 🎉 bella';
      final r = merge(base, 'Città 🎉 bellissima', 'Città 🎉🎉 bella');
      expect(r.isClean, isTrue);
      expect(r.text, 'Città 🎉🎉 bellissima');
    });

    test('a conflict after emoji has its range in UTF-16 code units', () {
      final r = merge('🎉 Città 👨‍👩‍👧 at 10', '🎉 Città 👨‍👩‍👧 at 11', '🎉 Città 👨‍👩‍👧 at 12');
      expect(r.conflicts.single.range.start, r.text.indexOf('11'));
      expect(r.conflicts.single.range.of(r.text), '11');
    });

    test('two conflicts and a clean change between them', () {
      final r = merge('one two three four five', 'ONE two three four 5', 'uno two three FOUR cinque');
      expect(r.text, 'ONE two three FOUR 5');
      expect([for (final c in r.conflicts) c.range.of(r.text)], ['ONE', '5']);
      expect([for (final c in r.conflicts) c.theirs], ['uno', 'cinque']);
    });

    test('an edit beside a deletion of the same words conflicts', () {
      final r = merge('keep this line\nand this\n', 'keep that line\nand this\n', 'and this\n');
      expect(r.isClean, isFalse);
      expect(r.text, 'keep that line\nand this\n');
    });

    test('insertions at the same place conflict unless equal', () {
      final r = merge('a c', 'a b c', 'a x c');
      expect(r.text, 'a b c');
      expect(r.conflicts.single.ours, 'b ');
      expect(r.conflicts.single.theirs, 'x ');
      expect(merge('a c', 'a b c', 'a b c').isClean, isTrue);
    });

    test('one side unchanged takes the other side', () {
      expect(merge('a', 'a', 'b').text, 'b');
      expect(merge('a', 'b', 'a').text, 'b');
      expect(merge('', 'new note', '').text, 'new note');
      expect(merge('x', '', 'x').text, '');
    });

    test('CRLF notes merge by word', () {
      const base = 'one two\r\nthree four\r\n';
      final r = merge(base, 'one 2\r\nthree four\r\n', 'one two\r\nthree four\r\nfive\r\n');
      expect(r.isClean, isTrue);
      expect(r.text, 'one 2\r\nthree four\r\nfive\r\n');
    });

    test('a large rewrite falls back', () {
      final base = [for (var i = 0; i < 3000; i++) 'w$i'].join(' ');
      final ours = [for (var i = 0; i < 3000; i++) 'o$i'].join(' ');
      final theirs = '$base tail';
      final r = merge(base, ours, theirs);
      expect(r.text, startsWith('o0'));
    });

    test('too many word changes fall back to lines', () {
      String line(String prefix, int i) => '$prefix$i a$i b$i c$i d$i\n';
      final base = [for (var i = 0; i < 300; i++) line('l', i)].join();
      // 200 lines with every word changed: far more than maxEditSteps word steps.
      final ours = [for (var i = 0; i < 300; i++) i < 200 ? line('x', i).toUpperCase() : line('l', i)].join();
      final theirs = '${base}the end\n';
      final r = merge(base, ours, theirs);
      expect(r.isClean, isTrue);
      expect(r.text, '${ours}the end\n');
    });

    test('random edits in separate places merge cleanly, either way round', () {
      final random = Random(11);
      for (var run = 0; run < 300; run++) {
        final count = 8 + random.nextInt(40);
        final base = [for (var i = 0; i < count; i++) 'w$i'];
        final split = count ~/ 2;
        List<String> edit(String tag, int from, int to) {
          final out = <String>[];
          for (var i = 0; i < count; i++) {
            final inside = i >= from && i < to;
            switch (inside ? random.nextInt(5) : 4) {
              case 0:
                out.add('$tag$i'); // replace
              case 1:
                break; // delete
              case 2:
                out.addAll(['$tag${i}i', base[i]]); // insert before
              default:
                out.add(base[i]);
            }
          }
          return out;
        }

        // Three untouched words between the two edited regions.
        final o = edit('o', 0, split - 2), t = edit('t', split + 1, count);
        final expected = [...o.sublist(0, o.indexOf('w${split - 2}')), ...t.sublist(t.indexOf('w${split - 2}'))];
        final r = merge(base.join(' '), o.join(' '), t.join(' '));
        expect(r.isClean, isTrue, reason: '${base.join(' ')}\n${o.join(' ')}\n${t.join(' ')}');
        expect(r.text, expected.join(' '));
        expect(merge(base.join(' '), t.join(' '), o.join(' ')).text, r.text);
      }
    });

    test('conflicts: ours or theirs at every overlap, the rest merged', () {
      final random = Random(3);
      for (var run = 0; run < 200; run++) {
        final base = [for (var i = 0; i < 20; i++) 'w$i'];
        final o = [...base], t = [...base];
        final same = random.nextInt(20);
        o[same] = 'o$same';
        t[same] = 't$same';
        final r = merge(base.join(' '), o.join(' '), t.join(' '));
        expect(r.text, o.join(' '));
        expect(r.conflicts.single.range.of(r.text), 'o$same');
        final rt = merge(base.join(' '), o.join(' '), t.join(' '), prefer: MergeSide.theirs);
        expect(rt.text, t.join(' '));
        expect(rt.conflicts.single.range.of(rt.text), 't$same');
      }
    });
  });

  group('union', () {
    test('keeps both days', () {
      const template = '# Today\n\n## Notes\n\n## Tasks\n';
      const ours = '# Today\n\n## Notes\nfrom phone\n\n## Tasks\n';
      const theirs = '# Today\n\n## Notes\n\n## Tasks\n- [ ] from ipad\n';
      final merged = TextMerge.union(ours, theirs);
      expect(merged, contains('from phone'));
      expect(merged, contains('- [ ] from ipad'));
      expect(merged.split('## Tasks'), hasLength(2));
      expect(TextMerge.union(template, template), template);
    });

    test('puts a line break between two different last lines', () {
      expect(TextMerge.union('a\nmine', 'a\ntheirs'), 'a\nmine\ntheirs');
      expect(TextMerge.union('', 'x'), 'x');
    });
  });

  group('blocks and edits', () {
    test('blocks split same and different', () {
      expect(TextMerge.blocks('a\nb\nc\n', 'a\nB\nc\n'), [
        const SameBlock('a\n'),
        const DifferentBlock(mine: 'b\n', theirs: 'B\n'),
        const SameBlock('c\n'),
      ]);
      expect(TextMerge.blocks('a\n', 'a\nb\n'), [const SameBlock('a\n'), const DifferentBlock(mine: '', theirs: 'b\n')]);
    });

    test('edits rebuild the new text', () {
      const old = 'First line\nSecond line with words\nThird';
      const new_ = 'First line!\nSecond line with other words\nThird\nFourth';
      final edits = TextMerge.edits(old, new_);
      expect(applyEdits(old, edits), new_);
      expect(edits.length, greaterThanOrEqualTo(3));
      expect(TextMerge.edits(old, old), isEmpty);
    });

    test('edits are UTF-16 ranges in the old text, ascending', () {
      const old = '🎉 Città bella 👨‍👩‍👧 fine';
      const new_ = '🎉 Città bellissima 👨‍👩‍👧 end';
      final edits = TextMerge.edits(old, new_);
      expect(edits.map((e) => e.range.of(old)), ['bella', 'fine']);
      expect(applyEdits(old, edits), new_);
    });

    test('random edits rebuild the new text', () {
      final random = Random(5);
      const alphabet = ['a', 'b', ' ', '\n', 'é', '🎉', '.', 'cd'];
      String gen() => List.generate(random.nextInt(30), (_) => alphabet[random.nextInt(alphabet.length)]).join();
      for (var run = 0; run < 1000; run++) {
        final old = gen(), new_ = gen();
        expect(applyEdits(old, TextMerge.edits(old, new_)), new_, reason: '"$old" → "$new_"');
      }
    });
  });
}
