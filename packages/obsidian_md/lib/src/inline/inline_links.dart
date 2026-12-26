part of 'inline_parser.dart';

// Bracket constructs: wikilinks and embeds, footnote references, Markdown links and images.

extension on _InlineParser {
  // Wikilinks [[target#heading|alias]] and embeds ![[target|size]].
  _Hit wikiLink(int p, int b, {required bool embed}) {
    final st = p + (embed ? 3 : 2);
    var x = st;
    while (x + 1 < b) {
      if (at(x) == rbracket && at(x + 1) == rbracket) break;
      if (at(x) == lbracket && at(x + 1) == lbracket) {
        _looked(x - st);
        return null;
      }
      x++;
    }
    if (!_looked(x - st) || x + 1 >= b || x == st) return null;
    var sepStart = -1, sepEnd = -1;
    for (var k = st; k < x; k++) {
      if (at(k) == pipe) {
        sepStart = k > st && at(k - 1) == backslash ? k - 1 : k;
        sepEnd = k + 1;
        break;
      }
    }
    final targetEnd = sepStart >= 0 ? sepStart : x;
    var h = st;
    while (h < targetEnd && at(h) != hash) {
      h++;
    }
    final target = s.substring(st, h).trim();
    String? heading, blockId;
    if (h < targetEnd) {
      final rest = s.substring(h + 1, targetEnd);
      final split = rest.indexOf('#^');
      if (rest.startsWith('^')) {
        blockId = rest.substring(1);
      } else if (split >= 0) {
        heading = rest.substring(0, split);
        blockId = rest.substring(split + 2);
      } else {
        heading = rest;
      }
      heading = heading?.trim();
      blockId = blockId?.trim();
      if (heading?.isEmpty ?? false) heading = null;
      if (blockId?.isEmpty ?? false) blockId = null;
    }
    if (target.isEmpty && heading == null && blockId == null) return null;
    final alias = sepStart >= 0 ? s.substring(sepEnd, x).trim() : null;
    final aliased = !embed && sepStart >= 0;
    return (
      InlineNode(
        embed ? InlineKind.embed : InlineKind.wikiLink,
        r(p, x + 2),
        content: aliased ? r(sepEnd, x) : r(st, x),
        markers: [aliased ? r(p, sepEnd) : r(p, st), r(x, x + 2)],
        target: WikiTarget(target, heading: heading, blockId: blockId, alias: alias),
      ),
      x + 2,
    );
  }

  // Footnotes [^label] and inline ^[text].
  _Hit footnoteReference(int p, int b) {
    var q = p + 2;
    while (q < b && at(q) != rbracket && at(q) != lbracket && !isWhitespace(at(q))) {
      q++;
    }
    if (!_looked(q - p) || q >= b || at(q) != rbracket || q == p + 2) return null;
    return (
      InlineNode(
        InlineKind.footnoteRef,
        r(p, q + 1),
        content: r(p + 2, q),
        markers: [r(p, p + 2), r(q, q + 1)],
        name: s.substring(p + 2, q),
      ),
      q + 1,
    );
  }

  _Hit inlineFootnote(int p, int b, int depth) {
    final x = closingBracket(p + 2, b);
    if (x == null || x == p + 2) return null;
    return (
      InlineNode(
        InlineKind.footnoteRef,
        r(p, x + 1),
        content: r(p + 2, x),
        markers: [r(p, p + 2), r(x, x + 1)],
        children: depth < _maxDepth ? parseRange(p + 2, x, depth + 1) : [textNode(p + 2, x)],
      ),
      x + 1,
    );
  }

  /// Index of the `]` closing an already-read `[`, skipping escapes and code spans.
  int? closingBracket(int from, int b) {
    var depth = 1, q = from;
    while (q < b && _looked(1)) {
      final c = at(q);
      if (c == backslash) {
        q += 2;
        continue;
      }
      if (c == lt) {
        // An autolink or a tag goes first: a `]` in it closes nothing.
        if (autolink(q, b) ?? inlineHtml(q, b) case (_, final next)) {
          q = next;
          continue;
        }
      }
      if (c == backtick) {
        final code = codeSpan(q, b);
        if (code != null) {
          q = code.$2;
          continue;
        }
        while (q < b && at(q) == backtick) {
          q++;
        }
        continue;
      }
      if (c == lbracket) {
        depth++;
      } else if (c == rbracket && --depth == 0) {
        return q;
      }
      q++;
    }
    return null;
  }

  // Links [text](url "title") and images ![alt](src); with the note's definitions, reference
  // links [text][label], [text][] and [text] too (CommonMark §6.3).
  _Hit link(int p, int b, {required bool image, required int depth}) {
    final ts = p + (image ? 2 : 1);
    final x = closingBracket(ts, b);
    if (x == null) return null;
    final inline = x + 1 < b && at(x + 1) == lparen ? _inlineLink(p, ts, x, b, image, depth) : null;
    final hit = inline ?? _referenceLink(p, ts, x, b, image, depth);
    // A link's text holds no other link: the inner one wins, the outer brackets are text (its
    // text's nodes kept, not parsed again: nested brackets would take exponential time).
    if (hit != null && !image && hit.$1.children.any((c) => c.walk.any((n) => n.kind == InlineKind.link))) {
      spilled = (textStart: ts, close: x, children: hit.$1.children);
      return null;
    }
    return hit;
  }

  /// `[text][label]`, `[text][]` or `[text]` (its `]` at [x]) when the note defines the label;
  /// null otherwise. `[text][label]` with no such definition is no link, not even `[text]`.
  _Hit _referenceLink(int p, int ts, int x, int b, bool image, int depth) {
    final defs = refs;
    if (defs == null || defs.isEmpty) return null;
    var end = x + 1;
    String? label;
    if (x + 1 < b && at(x + 1) == lbracket) {
      final close = linkLabelEnd(s, x + 2, b);
      if (close >= 0) {
        label = s.substring(x + 2, close);
        end = close + 1;
      } else if (x + 2 < b && at(x + 2) == rbracket) {
        end = x + 3;
      }
    }
    // `[text][]` and `[text]`: the text is the label.
    if (label == null && linkLabelEnd(s, ts, b) != x) return null;
    label ??= s.substring(ts, x);
    final def = defs[label];
    if (def == null) return null;
    final children = depth < _maxDepth
        ? parseRange(ts, x, depth + 1)
        : (x > ts ? [textNode(ts, x)] : const <InlineNode>[]);
    return (
      InlineNode(
        image ? InlineKind.image : InlineKind.link,
        r(p, end),
        content: r(ts, x),
        markers: [r(p, ts), r(x, end)],
        children: children,
        url: def.url,
        title: def.title,
        name: label,
      ),
      end,
    );
  }

  _Hit _inlineLink(int p, int ts, int x, int b, bool image, int depth) {
    var q = x + 2;
    // Spaces and tabs (CommonMark §6.3): a no-break space is part of the destination.
    void skipWs() {
      while (q < b && isSpaceOrTab(at(q))) {
        q++;
      }
    }

    skipWs();
    var ds = q, de = q;
    if (q < b && at(q) == lt) {
      ds = ++q;
      while (q < b && at(q) != gt && at(q) != lt) {
        if (at(q) == backslash) q++;
        q++;
      }
      if (q >= b || at(q) != gt) return null;
      de = q++;
    } else {
      var paren = 0;
      while (q < b) {
        final c = at(q);
        if (c == backslash && q + 1 < b) {
          q += 2;
          continue;
        }
        if (c <= space || c == 0x7F) break;
        if (c == lparen) {
          paren++;
        } else if (c == rparen) {
          if (paren == 0) break;
          paren--;
        }
        q++;
      }
      de = q < b ? q : b;
    }
    if (!_looked(q - x)) return null;
    skipWs();
    String? title;
    if (q < b && q > de && (at(q) == dquote || at(q) == squote || at(q) == lparen)) {
      final close = at(q) == lparen ? rparen : at(q);
      var t = q + 1;
      while (t < b && at(t) != close) {
        if (at(t) == backslash) t++;
        t++;
      }
      if (!_looked(t - q) || t >= b) return null;
      title = unescapeMarkdown(s.substring(q + 1, t));
      q = t + 1;
      skipWs();
    }
    if (q >= b || at(q) != rparen) return null;
    final dest = s.substring(ds, de);
    final children = depth < _maxDepth
        ? parseRange(ts, x, depth + 1)
        : (x > ts ? [textNode(ts, x)] : const <InlineNode>[]);
    return (
      InlineNode(
        image ? InlineKind.image : InlineKind.link,
        r(p, q + 1),
        content: r(ts, x),
        markers: [r(p, ts), r(x, q + 1)],
        children: children,
        url: dest,
        title: title,
      ),
      q + 1,
    );
  }
}
