import 'text_utils.dart';

/// Search input split into terms and filters (a subset of Obsidian's search):
/// - `word`: full text, prefix-matched (`fol` finds `folding`)
/// - `"exact phrase"`
/// - `-word`, `-"x y"`: leave out notes containing it
/// - `tag:#x` / `tag:x`: tagged x, nested-aware; `path:x` path contains x; `file:x` file name
///   contains x; `task:x` a task's text contains x; `task:` has open tasks
/// - any operator can be negated (`-tag:x`) and take a quoted value (`path:"My Folder"`)
///
/// Unknown `name:value` tokens are plain text.
final class ParsedSearch {
  factory ParsedSearch(String raw) {
    final s = ParsedSearch._();
    final scanner = _Scanner(raw);
    for (var token = scanner.next(); token != null; token = scanner.next()) {
      var body = token.text;
      var negated = false;
      if (!token.quoted && body.startsWith('-') && body.length > 1) {
        negated = true;
        body = body.substring(1);
      }
      final colon = body.indexOf(':');
      final kind = !token.quoted && !token.negatedQuote && colon >= 0
          ? FilterKind.values.asNameMap()[body.substring(0, colon).toLowerCase()]
          : null;
      if (kind != null) {
        var value = body.substring(colon + 1);
        if (value.isEmpty) value = scanner.quotedContinuation() ?? '';
        s.filters.add(SearchFilter(kind, value, negated: negated));
        continue;
      }
      final text = token.negatedQuote ? token.quotedBody : body;
      if (!hasSearchableCharacters(text)) continue;
      final term = SearchTerm(text, isPhrase: token.quoted || token.negatedQuote);
      (negated || token.negatedQuote ? s.excludedTerms : s.terms).add(term);
    }
    return s;
  }

  ParsedSearch._();

  final terms = <SearchTerm>[];
  final excludedTerms = <SearchTerm>[];
  final filters = <SearchFilter>[];

  bool get isEmpty => terms.isEmpty && excludedTerms.isEmpty && filters.isEmpty;

  /// FTS5 MATCH expression for the terms (all of them), or null.
  String? get matchExpression => terms.isEmpty ? null : terms.map(_fts).join(' ');

  /// FTS5 MATCH expression for any excluded term, or null.
  String? get exclusionExpression =>
      excludedTerms.isEmpty ? null : excludedTerms.map(_fts).join(' OR ');

  static String _fts(SearchTerm t) => t.isPhrase ? ftsQuoted(t.text) : '${ftsQuoted(t.text)}*';
}

final class SearchTerm {
  const SearchTerm(this.text, {this.isPhrase = false});
  final String text;
  final bool isPhrase;

  @override
  bool operator ==(Object other) => other is SearchTerm && other.text == text && other.isPhrase == isPhrase;

  @override
  int get hashCode => Object.hash(text, isPhrase);

  @override
  String toString() => isPhrase ? '"$text"' : text;
}

enum FilterKind { tag, path, file, task }

final class SearchFilter {
  const SearchFilter(this.kind, this.value, {this.negated = false});
  final FilterKind kind;
  final String value;
  final bool negated;

  @override
  bool operator ==(Object other) =>
      other is SearchFilter && other.kind == kind && other.value == value && other.negated == negated;

  @override
  int get hashCode => Object.hash(kind, value, negated);

  @override
  String toString() => '${negated ? '-' : ''}${kind.name}:$value';
}

final class _Token {
  const _Token(this.text, {this.quoted = false, this.negatedQuote = false, this.quotedBody = ''});
  final String text;
  final bool quoted;

  /// `-"phrase"`; [quotedBody] holds the phrase.
  final bool negatedQuote;
  final String quotedBody;
}

/// Splits on whitespace, honouring double quotes.
final class _Scanner {
  _Scanner(this.s);

  final String s;
  int i = 0;

  static const _quote = 0x22, _minus = 0x2D, _colon = 0x3A;

  _Token? next() {
    while (i < s.length && isWhitespaceUnit(s.codeUnitAt(i))) {
      i++;
    }
    if (i >= s.length) return null;
    if (s.codeUnitAt(i) == _quote) return _Token(_readQuoted(), quoted: true);
    if (s.codeUnitAt(i) == _minus && i + 1 < s.length && s.codeUnitAt(i + 1) == _quote) {
      i++;
      final body = _readQuoted();
      return _Token('-$body', negatedQuote: true, quotedBody: body);
    }
    final start = i;
    while (i < s.length && !isWhitespaceUnit(s.codeUnitAt(i))) {
      // An operator with a quoted value: `path:"My Folder"`.
      if (s.codeUnitAt(i) == _quote && i > start && s.codeUnitAt(i - 1) == _colon) break;
      i++;
    }
    return _Token(s.substring(start, i));
  }

  /// After an `op:` token, a `"quoted value"` right after it.
  String? quotedContinuation() => i < s.length && s.codeUnitAt(i) == _quote ? _readQuoted() : null;

  String _readQuoted() {
    i++; // the opening quote
    final start = i;
    while (i < s.length && s.codeUnitAt(i) != _quote) {
      i++;
    }
    final text = s.substring(start, i);
    if (i < s.length) i++; // the closing quote
    return text;
  }
}
