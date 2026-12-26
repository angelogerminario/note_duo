part of 'inline_parser.dart';

// Autolinks without `<…>`: bare URLs (`https://…`, which Obsidian links) and GFM's extended
// autolinks (`www.…`, `ftp://…`, an email address; GFM 0.29, "Autolinks (extension)").

/// What an autolink's URL opens: an email address with `mailto:`, a `www.` address with
/// `http://` (as GFM writes it; Safari moves a site that has https there), others as written.
String autolinkHref(String url) {
  if (url.startsWith('www.')) return 'http://$url';
  return url.contains('@') && !url.contains(':') ? 'mailto:$url' : url;
}

/// Ending a bare URL, these are left out of it (`;` too, see `_trimUrl`).
const _urlTrailing = {dot, comma, colon, bang, question, dquote, squote, star, underscore, tilde};

bool _isAsciiAlnum(int c) => isAsciiLetter(c) || isDigit(c);

extension on _InlineParser {
  /// A bare URL at [p] (`https://`, `http://`, `ftp://` in any case, or `www.`) at the start of
  /// a word or after `(`, `*`, `_`, `~`: up to a space or `<`, without trailing punctuation, an
  /// entity-like `&name;` or a `)` more than its `(`s. A `www.` address needs a valid domain
  /// (no `_` in its last two parts); a scheme's needs only some text.
  _Hit bareUrl(int p, int b) {
    if (p > lo && !_opensUrl(at(p - 1))) return null;
    final int body;
    var q = p;
    if (p + 4 <= b && at(p) == 0x77 && at(p + 1) == 0x77 && at(p + 2) == 0x77 && at(p + 3) == dot) {
      body = p + 4;
      q = _domainEnd(p, b);
      if (q < 0) return null;
    } else {
      final scheme = const ['https://', 'http://', 'ftp://'].where((x) => _hasScheme(p, b, x)).firstOrNull;
      if (scheme == null) return null;
      body = q = p + scheme.length;
    }
    while (q < b && !isWhitespace(at(q)) && at(q) != lt) {
      q++;
    }
    q = _trimUrl(p, body, q);
    if (q <= body) return null;
    return (InlineNode(InlineKind.autolink, r(p, q), content: r(p, q), url: s.substring(p, q)), q);
  }

  bool _opensUrl(int c) => isWhitespace(c) || c == lparen || c == star || c == underscore || c == tilde;

  /// [scheme] (lower case) at [p], in any case.
  bool _hasScheme(int p, int b, String scheme) {
    if (p + scheme.length > b) return false;
    for (var i = 0; i < scheme.length; i++) {
      final c = at(p + i);
      if ((isAsciiLetter(c) ? c | 0x20 : c) != scheme.codeUnitAt(i)) return false;
    }
    return true;
  }

  /// The end of the domain starting at [p]: letters, digits, `-` and `_` in parts split by `.`;
  /// -1 when one of its last two parts has a `_` (a host name can't).
  int _domainEnd(int p, int b) {
    var q = p, last = 0, beforeLast = 0;
    while (q < b) {
      final c = at(q);
      if (c == dot) {
        beforeLast = last;
        last = 0;
      } else if (c == underscore) {
        last++;
      } else if (c != minus && !_isAsciiAlnum(c) && (c < 0x80 || isWhitespace(c) || isPunctuation(c))) {
        break;
      }
      q++;
    }
    return !_looked(q - p) || last > 0 || beforeLast > 0 ? -1 : q;
  }

  /// [q] with the URL's trailing punctuation dropped, back to [min] at most.
  int _trimUrl(int p, int min, int q) {
    var opens = 0, closes = 0;
    for (var k = p; k < q; k++) {
      final c = at(k);
      if (c == lparen) opens++;
      if (c == rparen) closes++;
    }
    while (q > min) {
      final c = at(q - 1);
      if (c == semicolon) {
        // `&hl;` looks like an entity: it isn't the URL's. Another `;` is punctuation.
        var k = q - 2;
        while (k > min && _isAsciiAlnum(at(k))) {
          k--;
        }
        q = k < q - 2 && at(k) == amp ? k : q - 1;
      } else if (_urlTrailing.contains(c)) {
        q--;
      } else if (c == rparen && closes > opens) {
        closes--;
        q--;
      } else {
        break;
      }
    }
    return q;
  }

  /// Text `[a, b)` into [out], an email address in it an autolink (GFM: `foo+x@bar.baz`).
  void textWithEmails(List<InlineNode> out, int a, int b) {
    var from = a;
    for (var k = a; k < b; k++) {
      if (at(k) != atSign) continue;
      final email = _email(from, k, b);
      if (email == null) continue;
      if (email.start > from) out.add(textNode(from, email.start));
      out.add(InlineNode(InlineKind.autolink, email, content: email, url: email.of(s)));
      from = email.end;
      k = from - 1;
    }
    if (b > from) out.add(textNode(from, b));
  }

  /// The address around the `@` at [k], within `[a, b)`: letters, digits, `.`, `+`, `-`, `_`
  /// before it (not after a `/`); after it, parts of letters, digits, `-` and `_` split by `.`,
  /// at least two, the last ending in a letter or digit (a trailing `.` is left out).
  SourceRange? _email(int a, int k, int b) {
    var start = k;
    while (start > a && _emailLocal(at(start - 1))) {
      start--;
    }
    if (start == k || (start > lo && at(start - 1) == slash)) return null;
    if (k + 1 >= b || at(k + 1) == dot) return null;
    var end = k + 1, dots = 0;
    while (end < b) {
      final c = at(end);
      if (c == dot && end + 1 < b && _isAsciiAlnum(at(end + 1))) {
        dots++;
      } else if (!_isAsciiAlnum(c) && c != minus && c != underscore) {
        break;
      }
      end++;
    }
    if (!_looked(end - start) || dots == 0 || !_isAsciiAlnum(at(end - 1))) return null;
    return SourceRange(start, end);
  }

  bool _emailLocal(int c) => _isAsciiAlnum(c) || c == dot || c == plus || c == minus || c == underscore;
}
