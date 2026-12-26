import 'package:test/test.dart';
import 'package:vault_index/src/search_query.dart';

import 'support.dart';

// Full-text search and the quick switcher.

void main() {
  final index = makeIndex([
    Note('Projects/Duo App.md',
        title: 'Duo App', body: 'The folding phone needs a notebook spread.', tags: ['project'], modified: 3),
    Note('Recipes/Pasta.md', title: 'Pasta', body: 'Boil water. Add pasta. Café crème after.', tags: ['food'], modified: 2),
    Note('Ideas.md',
        title: 'Ideas', body: 'A phone that folds. Notebook ideas for later.', tasks: [task('Buy a new phone')], modified: 1),
  ]);

  List<String> search(String query) => paths(index.search(query, limit: 20).map((h) => h.path));

  test('free text, prefix-matched', () {
    expect(search('phone').toSet(), {'Projects/Duo App.md', 'Ideas.md'});
    expect(search('fold').toSet(), {'Projects/Duo App.md', 'Ideas.md'}); // folding, folds
    expect(search('phone notebook spread'), ['Projects/Duo App.md']);
  });

  test('title matches rank higher', () {
    expect(search('ideas').first, 'Ideas.md');
  });

  test('phrases and exclusions', () {
    expect(search('"notebook spread"'), ['Projects/Duo App.md']);
    expect(search('phone -spread'), ['Ideas.md']);
    expect(search('phone -"notebook spread"'), ['Ideas.md']);
  });

  test('operators', () {
    expect(search('tag:#project'), ['Projects/Duo App.md']);
    expect(search('phone -tag:project'), ['Ideas.md']);
    expect(search('path:recipes'), ['Recipes/Pasta.md']);
    expect(search('path:"Projects" phone'), ['Projects/Duo App.md']);
    expect(search('file:pasta'), ['Recipes/Pasta.md']);
    expect(search('task:phone'), ['Ideas.md']);
    expect(search('task:'), ['Ideas.md']);
  });

  test('diacritics are ignored', () {
    expect(search('cafe creme'), ['Recipes/Pasta.md']);
  });

  test('snippet ranges point at the matches', () {
    final hit = index.search('notebook', limit: 5).first;
    expect(hit.matchRanges, isNotEmpty);
    for (final r in hit.matchRanges) {
      expect(r.of(hit.snippet).toLowerCase(), 'notebook');
    }
    expect(hit.snippet, isNot(contains('\x02')));
    expect(hit.score, greaterThan(0));
  });

  test('empty and junk queries', () {
    expect(search(''), isEmpty);
    expect(search('   '), isEmpty);
    expect(search('!!! ***'), isEmpty);
    expect(search('"unterminated'), isEmpty);
    expect(search('AND OR NOT'), isEmpty); // FTS keywords are quoted, not operators
    expect(index.search('phone', limit: 0), isEmpty);
  });

  test('the parser splits tokens', () {
    final parsed = ParsedSearch('hello "big world" -bad -"no way" tag:#x -path:"A B" foo:bar');
    expect(parsed.terms, const [SearchTerm('hello'), SearchTerm('big world', isPhrase: true), SearchTerm('foo:bar')]);
    expect(parsed.excludedTerms, const [SearchTerm('bad'), SearchTerm('no way', isPhrase: true)]);
    expect(parsed.filters,
        const [SearchFilter(FilterKind.tag, '#x'), SearchFilter(FilterKind.path, 'A B', negated: true)]);
  });

  test('the quick switcher ranks exact, prefix, then fuzzy', () {
    final index = makeIndex([
      Note('Duo App.md', title: 'Duo App', modified: 1),
      Note('Daily/2026-11-08.md', modified: 5),
      Note('Dogs.md', title: 'Dogs', aliases: ['Puppies'], modified: 2),
      Note('Projects/Different Universe Overview.md', modified: 3),
    ]);
    String? best(String q) => index.quickSwitcher(q, limit: 10).firstOrNull?.path.value;
    expect(best('duo'), 'Duo App.md');
    expect(best('dap'), 'Duo App.md');
    expect(best('duov'), 'Projects/Different Universe Overview.md');
    expect(best('pupp'), 'Dogs.md');
    expect(best('projects/diff'), 'Projects/Different Universe Overview.md');
    expect(index.quickSwitcher('zzz', limit: 10), isEmpty);
    // An empty query gives the recent notes.
    expect(paths(index.quickSwitcher('', limit: 2).map((n) => n.path)),
        ['Daily/2026-11-08.md', 'Projects/Different Universe Overview.md']);
  });
}
