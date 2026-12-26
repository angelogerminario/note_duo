part of 'inline_parser.dart';

// Atomic inline constructs. Each returns the node and the offset after it, or null when the
// syntax doesn't match (the caller then treats the character as text).

/// Inline HTML tags Obsidian renders that can't run scripts. Others stay text.
const safeInlineHtmlTags = {'br', 'u', 'sub', 'sup', 'kbd', 'mark', 'details', 'summary', 'span'};

/// Characters a tag may contain after `#`: ASCII letters, digits, `_`, `-`, `/`, and any
/// letter, number, mark, symbol or emoji beyond ASCII (Obsidian allows `#日本語`, `#tag/😀`).
final _tagBody = RegExp(
  // ignore: valid_regexps, the lint reads it without `unicode: true` (\p{…} is valid with it)
  r'(?:[A-Za-z0-9_\-/]|[\p{L}\p{N}\p{M}\p{So}\p{Emoji_Presentation}\u{200D}\u{FE00}-\u{FE0F}])+',
  unicode: true,
);

typedef _Hit = (InlineNode, int)?;

/// An email address in `<…>` (CommonMark §6.5: no `\`, a domain of labels of at most 63).
final _angleEmail = RegExp(
  r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?"
  r'(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$',
);

extension on _InlineParser {
  // Code `x`.
  _Hit codeSpan(int p, int b) {
    var q = p;
    while (q < b && at(q) == backtick) {
      q++;
    }
    final n = q - p;
    var x = q;
    while (x < b) {
      if (at(x) != backtick) {
        x++;
        if (!_looked(1)) return null;
        continue;
      }
      var y = x;
      while (y < b && at(y) == backtick) {
        y++;
      }
      if (y - x == n) {
        var cs = q, ce = x;
        bool sp(int c) => c == space || c == lf;
        if (ce - cs >= 2 && sp(at(cs)) && sp(at(ce - 1))) {
          var allSpace = true;
          for (var k = cs; k < ce && allSpace; k++) {
            allSpace = sp(at(k));
          }
          if (!allSpace) {
            cs++;
            ce--;
          }
        }
        return (InlineNode(InlineKind.code, r(p, y), content: r(cs, ce), markers: [r(p, q), r(x, y)]), y);
      }
      x = y;
    }
    return null;
  }

  // Math $x$ and $$x$$. `$5 and $10` stays text: the closing `$` can't follow a space or
  // precede a digit.
  _Hit inlineMath(int p, int b) {
    if (p + 1 < b && at(p + 1) == dollar) {
      var x = p + 2;
      while (x + 1 < b) {
        if (at(x) == backslash) {
          x += 2;
          continue;
        }
        if (at(x) == dollar && at(x + 1) == dollar) {
          if (x == p + 2) return null;
          return (
            InlineNode(
              InlineKind.math,
              r(p, x + 2),
              content: r(p + 2, x),
              markers: [r(p, p + 2), r(x, x + 2)],
            ),
            x + 2,
          );
        }
        x++;
      }
      _looked(x - p);
      return null;
    }
    if (p + 1 >= b || isWhitespace(at(p + 1))) return null;
    var x = p + 1;
    while (x < b) {
      final c = at(x);
      if (c == backslash) {
        x += 2;
        continue;
      }
      if (c == dollar &&
          x > p + 1 &&
          !isWhitespace(at(x - 1)) &&
          at(x - 1) != dollar &&
          !(x + 1 < b && (isDigit(at(x + 1)) || at(x + 1) == dollar))) {
        return (
          InlineNode(InlineKind.math, r(p, x + 1), content: r(p + 1, x), markers: [r(p, p + 1), r(x, x + 1)]),
          x + 1,
        );
      }
      x++;
    }
    _looked(x - p);
    return null;
  }

  // Comments %% hidden %%.
  _Hit inlineComment(int p, int b) {
    if (p + 1 >= b || at(p + 1) != percent) return null;
    final close = s.indexOf('%%', p + 2);
    if (!_looked((close < 0 ? s.length : close) - p)) return null;
    if (close < 0 || close + 2 > b) return null;
    return (
      InlineNode(
        InlineKind.comment,
        r(p, close + 2),
        content: r(p + 2, close),
        markers: [r(p, p + 2), r(close, close + 2)],
      ),
      close + 2,
    );
  }

  // Autolinks <https://…> and <me@x.org>.
  _Hit autolink(int p, int b) {
    var q = p + 1;
    if (q >= b) return null;
    _Hit node(int end) => (
      InlineNode(
        InlineKind.autolink,
        r(p, end + 1),
        content: r(p + 1, end),
        markers: [r(p, p + 1), r(end, end + 1)],
        url: s.substring(p + 1, end),
      ),
      end + 1,
    );
    if (isAsciiLetter(at(q))) {
      final s0 = q;
      while (q < b && (isAsciiLetter(at(q)) || isDigit(at(q)) || const [plus, dot, minus].contains(at(q)))) {
        q++;
      }
      if (q < b && at(q) == colon && q - s0 >= 2 && q - s0 <= 32) {
        q++;
        while (q < b && at(q) != gt && at(q) != lt && !isWhitespace(at(q))) {
          q++;
        }
        return q < b && at(q) == gt ? node(q) : null;
      }
    }
    q = p + 1;
    while (q < b && at(q) != gt && at(q) != lt && !isWhitespace(at(q))) {
      q++;
    }
    if (!_looked(q - p) || q >= b || at(q) != gt || !_angleEmail.hasMatch(s.substring(p + 1, q))) return null;
    return node(q);
  }

  // Safe-subset HTML tags only (`<kbd>`, `</kbd>`, `<br/>`…).
  _Hit inlineHtml(int p, int b) {
    var q = p + 1;
    var closing = false;
    if (q < b && at(q) == slash) {
      closing = true;
      q++;
    }
    final ns = q;
    while (q < b && (isAsciiLetter(at(q)) || isDigit(at(q)))) {
      q++;
    }
    if (q == ns || q >= b) return null;
    final name = s.substring(ns, q).toLowerCase();
    if (!safeInlineHtmlTags.contains(name)) return null;
    if (!(at(q) == gt || at(q) == slash || isSpaceOrTab(at(q)))) return null;
    while (q < b && at(q) != gt) {
      final c = at(q);
      if (c == lt || c == lf) return null;
      if (c == dquote || c == squote) {
        var t = q + 1;
        while (t < b && at(t) != c) {
          t++;
        }
        if (!_looked(t - q) || t >= b) return null;
        q = t;
      }
      q++;
    }
    if (q >= b) return null;
    final range = r(p, q + 1);
    return (InlineNode(InlineKind.html, range, markers: [range], name: closing ? '/$name' : name), q + 1);
  }

  // Tags #tag, #area/sub, #日本語: after a space or at the line start, not only digits.
  _Hit tag(int p, int b) {
    if (p > lo && !isWhitespace(at(p - 1))) return null;
    final m = _tagBody.matchAsPrefix(s, p + 1);
    if (m == null) return null;
    final end = m.end < b ? m.end : b;
    var hasNonDigit = false;
    for (var k = p + 1; k < end && !hasNonDigit; k++) {
      hasNonDigit = !isDigit(at(k));
    }
    if (end <= p + 1 || !hasNonDigit) return null;
    return (
      InlineNode(InlineKind.tag, r(p, end), content: r(p + 1, end), name: s.substring(p + 1, end)),
      end,
    );
  }
}
