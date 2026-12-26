import 'package:test/test.dart';
import 'package:vault_index/vault_index.dart';

// Where a fuzzy match's letters are, for the rows that show them.
void main() {
  List<String> letters(String query, String name) => [
        for (final (start, end) in FuzzyMatcher(query).matches(name)) name.substring(start, end),
      ];

  test('a part of the name, in any case, is one range', () {
    expect(FuzzyMatcher('road').matches('The Roadmap'), [(4, 8)]);
    expect(letters('ROAD', 'The Roadmap'), ['Road']);
  });

  test('scattered letters are where the score finds them, neighbours together', () {
    expect(letters('mtg', 'Meeting'), ['M', 't', 'g']);
    expect(letters('nwta', 'New Tab'), ['N', 'w', 'Ta']);
  });

  test('scattered letters begin at a word’s start; anywhere else they are not a match', () {
    final bud = FuzzyMatcher('bud');
    expect(bud.score('3 May, Under a dome'), isNull);
    expect(bud.matches('3 May, Under a dome'), isEmpty);
    expect(letters('dap', 'Wide Duo App'), ['D', 'Ap']);
  });

  test('a whole run found leaves the scattered ones out; without one they stay', () {
    double score(String name) => FuzzyMatcher('plan').score(name)!;
    expect(FuzzyMatcher.withoutNoise(['The Plan', 'Pool and garden'], score), ['The Plan']);
    expect(FuzzyMatcher.withoutNoise(['Pool and garden'], score), ['Pool and garden']);
  });

  test('no match, no query: none', () {
    expect(FuzzyMatcher('xyz').matches('Ideas'), isEmpty);
    expect(FuzzyMatcher('').matches('Ideas'), isEmpty);
  });

  test('ranges are UTF-16, past an emoji', () {
    expect(FuzzyMatcher('plan').matches('🚀 Plan'), [(3, 7)]);
    expect(letters('🚀p', '🚀 Plan'), ['🚀', 'P']);
  });
}
