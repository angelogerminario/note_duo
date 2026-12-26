import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'support.dart';

// GFM's extended autolinks (www., ftp://, email addresses) and the bare URLs Obsidian links.

List<String?> urls(String s) => [for (final a in all(inl(s), InlineKind.autolink)) a.url];

void main() {
  test('www. and ftp:// are links at a word’s start or after ( * _ ~, not inside a word', () {
    expect(urls('Visit www.commonmark.org/help for more.'), ['www.commonmark.org/help']);
    expect(urls('FTP://foo.bar.baz. (www.a.org) *www.b.org* _www.c.org/x_ ~~www.d.org~~'), [
      'FTP://foo.bar.baz',
      'www.a.org',
      'www.b.org',
      'www.c.org/x',
      'www.d.org',
    ]);
    expect(urls('xwww.a.org awww.b.org WWW.c.org www. ftp:// ftpx://a.b'), isEmpty);
    expect(all(inl('*www.b.org*'), InlineKind.emphasis), hasLength(1), reason: 'the * stays a delimiter');
  });

  test('a www. domain has no _ in its last two parts; its path ends at a space or <', () {
    expect(urls('www.a_b.example.com www.x.y_z.com www.x.y.z_w www.commonmark.org/he<lp'), [
      'www.a_b.example.com',
      'www.commonmark.org/he',
    ]);
    expect(urls('_www.c.org_'), isEmpty, reason: 'its _ is in the last part, as on GitHub');
  });

  test('trailing punctuation, an entity-like &name; and unbalanced ) are left out', () {
    expect(urls('www.a.org/a.b. www.a.org/x?! www.a.org/x;'), [
      'www.a.org/a.b',
      'www.a.org/x',
      'www.a.org/x',
    ]);
    expect(urls('www.g.com/search?q=commonmark&hl=en www.g.com/search?q=commonmark&hl;'), [
      'www.g.com/search?q=commonmark&hl=en',
      'www.g.com/search?q=commonmark',
    ]);
    expect(urls('www.g.com/q=M+(b) www.g.com/q=M+(b))) (www.g.com/q=M+(b)) www.g.com/q=(b))+ok'), [
      'www.g.com/q=M+(b)',
      'www.g.com/q=M+(b)',
      'www.g.com/q=M+(b)',
      'www.g.com/q=(b))+ok',
    ]);
  });

  test('an email address is a link: + only before the @, at least one dot after, no -/_ last', () {
    expect(urls("hello@mail+xyz.example isn't one, hello+xyz@mail.example is."), ['hello+xyz@mail.example']);
    expect(urls('a.b-c_d@a.b a.b-c_d@a.b. a.b-c_d@a.b- a.b-c_d@a.b_ me@localhost x@.org a/b@c.de'), [
      'a.b-c_d@a.b',
      'a.b-c_d@a.b',
    ]);
    const s = 'Mail a@b.co or _c@d.co_ (e@f.co).';
    final n = inl(s);
    expect(urls(s), ['a@b.co', 'c@d.co', 'e@f.co']);
    expect([for (final a in all(n, InlineKind.autolink)) str(s, a.range)], ['a@b.co', 'c@d.co', 'e@f.co']);
    expect(all(n, InlineKind.emphasis), hasLength(1), reason: 'an address inside emphasis too');
    expect(urls('`a@b.co` https://u@h.co/p'), [
      'https://u@h.co/p',
    ], reason: 'not in code, not twice in a URL');
  });

  test('<…> email addresses follow CommonMark’s pattern (no backslash; a domain needs no dot)', () {
    expect(urls(r'<foo@bar.example.com> <foo\+@bar.example.com> <me@localhost> <a@b_c>'), [
      'foo@bar.example.com',
      'me@localhost',
    ]);
  });

  test('autolinkHref: mailto: for an address, http:// before www., others as written', () {
    expect(
      [
        for (final u in ['a@b.co', 'www.x.org/p', 'https://u@h.co', 'ftp://f.org', 'mailto:a@b.co'])
          autolinkHref(u),
      ],
      ['mailto:a@b.co', 'http://www.x.org/p', 'https://u@h.co', 'ftp://f.org', 'mailto:a@b.co'],
    );
  });

  test('symbols count as punctuation next to * and _ (CommonMark 0.31), emoji too', () {
    for (final s in [r'*$*alpha', '*£*bravo', '*€*charlie', '*😀*x']) {
      expect(all(inl(s), InlineKind.emphasis), isEmpty, reason: s);
    }
    expect(all(inl('x *😀* y'), InlineKind.emphasis), hasLength(1));
  });
}
