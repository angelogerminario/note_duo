// An element's own menu: taken away around its text or with it, that one alone.
import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'edit_support.dart';

void main() {
  group('UnwrapElement', () {
    void unwraps(String name, String from, String to) =>
        test(name, () => expect(run(const UnwrapElement(), from), to));

    unwraps(
      'a callout becomes its title and its text',
      'a\n\n> [!tip]- ‸Hi\n> one\n>\n> - two\n\nb',
      'a\n\n‸Hi\none\n\n- two\n\nb',
    );
    unwraps('without a title its header goes', '> [!note]‸\n> one\nb', '‸one\nb');
    unwraps('only a header, no title', 'a\n> [!note]‸\n', 'a\n‸\n');
    unwraps(
      'one inside another: the outer one stays',
      '> [!a] A\n> x\n> > [!b] ‸B\n> > y\n> z',
      '> [!a] A\n> x\n> ‸B\n> y\n> z',
    );
    unwraps(
      'the outer one: the inner one stays',
      '> [!a] ‸A\n> x\n> > [!b] B\n> > y',
      '‸A\nx\n> [!b] B\n> y',
    );
    unwraps('one right over another', '> [!a] ‸A\n> x\n> [!b] B\n> y', '‸A\nx\n> [!b] B\n> y');
    unwraps(
      'one right under another: not read on as its text',
      '> [!a] A\n> x\n> [!b] ‸B\n> y',
      '> [!a] A\n> x\n\n‸B\ny',
    );
    unwraps('one with code in it', '> [!a] ‸A\n> ```\n> x\n> ```', '‸A\n```\nx\n```');
    unwraps('code loses its fences', 'a\n```dart\n‸x\ny\n```\nb', 'a\n‸x\ny\nb');
    unwraps('code in a callout', '> [!a]\n> ```\n> ‸x\n> ```\n> b', '> [!a]\n> ‸x\n> b');

    test('CRLF stays', () {
      const text = '> [!a] T\r\n> x\r\n';
      expect(engine.apply(const UnwrapElement(), text, const SourceRange(2, 2))!.applyTo(text), 'T\r\nx\r\n');
    });

    test('not for text, a quote or an open fence', () {
      for (final t in ['‸a', '> ‸a', '```\n‸a']) {
        expect(run(const UnwrapElement(), t), isNull, reason: t);
      }
    });
  });

  group('RemoveElement', () {
    void removes(String name, String from, String to) =>
        test(name, () => expect(run(const RemoveElement(), from), to));

    removes('a callout with its text', 'a\n\n> [!a]‸ A\n> x\n\nb', 'a\n\n‸b');
    removes('that callout, not the one under it', '> [!a]‸ A\n> x\n> [!b] B', '‸> [!b] B');
    removes('one inside another', '> [!a] A\n> x\n> > [!b]‸ B\n> > y\n> z', '> [!a] A\n> x\n‸> z');
    removes('code in a callout, not the callout', '> [!a] A\n> ```‸\n> x\n> ```\n> z', '> [!a] A\n‸> z');
    removes('a picture, not the lines round it', 'a\n![[p.png]]‸\nb', 'a\n‸b');
    removes('the last of the note', 'a\n\n![[p.png]]‸', 'a\n‸');
    removes('the only one', '![[p.png]]‸', '‸');
    removes('one empty line stays between its neighbours', 'a\n\n\$\$‸\nx\n\$\$\n\nb', 'a\n\n‸b');
  });

  group('SetCalloutType', () {
    test('changes the type of that callout only', () {
      expect(
        run(const SetCalloutType('warning'), '> [!a]- A\n> > [!b]+ ‸B'),
        '> [!a]- A\n> > [!warning]+ ‸B',
      );
      expect(run(const SetCalloutType('tip'), '> ‸x'), isNull);
    });
  });
}
