import '../chars.dart';
import '../source_range.dart';
import 'inline_node.dart';
import 'link_refs.dart';
import 'unescape.dart';

part 'inline_autolinks.dart';
part 'inline_constructs.dart';
part 'inline_links.dart';

/// Parses `source[start, end)` — one line's content or one table cell — into inline nodes
/// with ranges in [source]. Plain text between constructs comes back as [InlineKind.text]
/// nodes, so the nodes cover the whole range in order.
///
/// With [blockId], a trailing ` ^block-id` becomes an [InlineKind.blockId] node (paragraphs,
/// list items, quotes; not headings, whose links use the heading text).
///
/// Pass 1 scans left to right for atomic constructs (code, math, links, wikilinks, tags…),
/// text and delimiter runs (`*`, `_`, `~~`, `==`); pass 2 pairs the delimiters as CommonMark
/// does, with `~~` strikethrough and `==` highlight (exactly two characters each).
///
/// [refs]: the note's link reference definitions, for `[text][label]` (none without them).
List<InlineNode> parseInline(String source, [int start = 0, int? end, bool blockId = false, LinkRefs? refs]) {
  final e = end ?? source.length;
  if (start >= e) return const [];
  final parser = _InlineParser(source, start, e, refs);
  if (blockId) {
    final caret = _trailingBlockId(source, start, trimEnd(source, start, e));
    if (caret >= 0) {
      final idEnd = trimEnd(source, start, e);
      final id = InlineNode(
        InlineKind.blockId,
        SourceRange(caret, idEnd),
        content: SourceRange(caret + 1, idEnd),
        markers: [SourceRange(caret, idEnd)],
        name: source.substring(caret + 1, idEnd),
      );
      final before = trimEnd(source, start, caret);
      return [...parser.parseRange(start, before, 0), id];
    }
  }
  return parser.parseRange(start, e, 0);
}

/// Offset of `^` in a trailing `^block-id` that starts the line or follows a space; -1 if none.
int _trailingBlockId(String s, int start, int end) {
  var k = end;
  while (k > start) {
    final c = s.codeUnitAt(k - 1);
    if (!(isAsciiLetter(c) || isDigit(c) || c == minus)) break;
    k--;
  }
  if (k == end || k - 1 < start || s.codeUnitAt(k - 1) != caret) return -1;
  final at = k - 1;
  return at == start || isSpaceOrTab(s.codeUnitAt(at - 1)) ? at : -1;
}

sealed class _Tok {}

final class _Text extends _Tok {
  _Text(this.start, this.end);
  final int start;
  int end;
}

final class _Node extends _Tok {
  _Node(this.node);
  final InlineNode node;
}

final class _Delim extends _Tok {
  _Delim(this.char, this.start, this.end, this.canOpen, this.canClose) : count = end - start;
  final int char;
  int start, end;

  /// Length of the original run (CommonMark's "rule of 3").
  final int count;
  final bool canOpen, canClose;
}

const _maxDepth = 8;

/// Emphasis nesting cap: deeper runs stay literal so tree walks can't overflow the stack.
const _maxEmphasisNesting = 48;

const _specials = r'\`$%<![^#*_~=hHfFw&';
final _isSpecial = List<bool>.generate(128, (c) => _specials.codeUnits.contains(c));

final class _InlineParser {
  _InlineParser(this.s, this.lo, this.hi, this.refs);

  final String s;
  final LinkRefs? refs;

  /// Set by `link` when its text holds a link: its `[` is text, its text's nodes go in as
  /// they are, and the scan goes on at its `]`.
  ({int textStart, int close, List<InlineNode> children})? spilled;

  /// How many more characters may be looked over for something's end. A line of thousands of `[` looks to
  /// its own end from each; past this the rest of it is text. No line a person writes comes near.
  int _looks = 2000000;

  /// [count] characters looked over; whether there are looks left.
  bool _looked(int count) => (_looks -= count) > 0;

  /// Bounds of the line: flanking rules look at most this far.
  final int lo, hi;

  int at(int i) => s.codeUnitAt(i);

  SourceRange r(int a, int b) => SourceRange(a, b);

  InlineNode textNode(int a, int b) =>
      InlineNode(InlineKind.text, SourceRange(a, b), content: SourceRange(a, b));

  void _appendText(List<_Tok> toks, int a, int b) {
    if (b <= a) return;
    final last = toks.isEmpty ? null : toks.last;
    if (last is _Text && last.end == a) {
      last.end = b;
    } else {
      toks.add(_Text(a, b));
    }
  }

  List<InlineNode> parseRange(int a, int b, int depth) {
    final toks = <_Tok>[];
    var p = a;
    while (p < b) {
      final c = at(p);
      final (InlineNode, int)? hit = switch (c) {
        _ when _looks <= 0 => null,
        backslash => _escape(p, b),
        amp => _entity(p, b),
        backtick => codeSpan(p, b),
        dollar => inlineMath(p, b),
        percent => inlineComment(p, b),
        lt => autolink(p, b) ?? inlineHtml(p, b),
        bang when p + 2 < b && at(p + 1) == lbracket && at(p + 2) == lbracket =>
          wikiLink(p, b, embed: true) ?? link(p, b, image: true, depth: depth),
        bang when p + 1 < b && at(p + 1) == lbracket => link(p, b, image: true, depth: depth),
        lbracket when p + 1 < b && at(p + 1) == lbracket =>
          wikiLink(p, b, embed: false) ?? link(p, b, image: false, depth: depth),
        lbracket when p + 1 < b && at(p + 1) == caret =>
          footnoteReference(p, b) ?? link(p, b, image: false, depth: depth),
        lbracket => link(p, b, image: false, depth: depth),
        caret when p + 1 < b && at(p + 1) == lbracket => inlineFootnote(p, b, depth),
        hash => tag(p, b),
        0x68 || 0x48 || 0x66 || 0x46 || 0x77 => bareUrl(p, b), // h, H, f, F, w
        _ => null,
      };
      if (hit != null) {
        toks.add(_Node(hit.$1));
        p = hit.$2;
        continue;
      }
      if (spilled case final spill?) {
        spilled = null;
        _appendText(toks, p, spill.textStart);
        for (final c in spill.children) {
          if (c.kind == InlineKind.text && c.markers.isEmpty) {
            _appendText(toks, c.range.start, c.range.end);
          } else {
            toks.add(_Node(c));
          }
        }
        p = spill.close;
        continue;
      }
      switch (c) {
        case star || underscore || tilde || equals:
          p = _delimiterRun(toks, p, b);
        case backtick || dollar:
          // An unmatched run stays text as a whole (`` ` `` can't open later in the run).
          var q = p;
          while (q < b && at(q) == c) {
            q++;
          }
          if (c == dollar && q - p > 2) q = p + 2;
          _appendText(toks, p, q);
          p = q;
        default:
          var q = p + 1;
          while (q < b) {
            final x = at(q);
            if (x < 128 && _isSpecial[x]) break;
            q++;
          }
          _appendText(toks, p, q);
          p = q;
      }
    }
    _processEmphasis(toks);
    return _finish(toks);
  }

  (InlineNode, int)? _escape(int p, int b) {
    if (p + 1 >= b || !isAsciiPunct(at(p + 1))) return null;
    return (
      InlineNode(InlineKind.text, r(p, p + 2), content: r(p + 1, p + 2), markers: [r(p, p + 1)]),
      p + 2,
    );
  }

  /// A character reference (`&amp;`, `&#35;`): [InlineNode.name] is what it stands for. It
  /// opens no syntax (`&#42;a&#42;` is no emphasis).
  (InlineNode, int)? _entity(int p, int b) {
    final (text, next) = entityAt(s, p, b) ?? (null, p);
    return text == null ? null : (InlineNode(InlineKind.entity, r(p, next), name: text), next);
  }

  /// Pushes a delimiter run (or text for runs that can't delimit); returns the next position.
  int _delimiterRun(List<_Tok> toks, int p, int b) {
    final c = at(p);
    var q = p;
    while (q < b && at(q) == c) {
      q++;
    }
    if ((c == tilde || c == equals) && q - p != 2) {
      _appendText(toks, p, q);
      return q;
    }
    final before = p > lo ? codePointBefore(s, p, lo) : lf;
    final after = q < hi ? codePointAt(s, q, hi) : lf;
    final wsB = isWhitespace(before), wsA = isWhitespace(after);
    final pB = isPunctuation(before), pA = isPunctuation(after);
    final left = !wsA && (!pA || wsB || pB);
    final right = !wsB && (!pB || wsA || pA);
    var canOpen = left, canClose = right;
    if (c == underscore) {
      canOpen = left && (!right || pB);
      canClose = right && (!left || pA);
    }
    toks.add(_Delim(c, p, q, canOpen, canClose));
    return q;
  }

  /// CommonMark's "process emphasis", over the whole token list.
  void _processEmphasis(List<_Tok> toks) {
    final bottoms = <int, int>{};
    var i = 0;
    while (i < toks.length) {
      final closer = toks[i];
      if (closer is! _Delim || !closer.canClose || closer.end <= closer.start) {
        i++;
        continue;
      }
      final isEmph = closer.char == star || closer.char == underscore;
      final key = closer.char * 8 + (closer.canOpen ? 4 : 0) + closer.count % 3;
      final floor = bottoms[key] ?? -1;
      var found = -1;
      for (var j = i - 1; j > floor; j--) {
        final op = toks[j];
        if (op is! _Delim || op.char != closer.char || !op.canOpen || op.end <= op.start) continue;
        if (isEmph &&
            (op.canClose || closer.canOpen) &&
            (op.count + closer.count) % 3 == 0 &&
            !(op.count % 3 == 0 && closer.count % 3 == 0)) {
          continue;
        }
        found = j;
        break;
      }
      if (!_looked(i - (found < 0 ? floor : found))) return;
      if (found < 0 || _nesting(toks.sublist(found + 1, i)) >= _maxEmphasisNesting) {
        bottoms[key] = i - 1;
        if (!closer.canOpen) toks[i] = _Text(closer.start, closer.end);
        i++;
        continue;
      }
      final opener = toks[found] as _Delim;
      final olen = opener.end - opener.start, clen = closer.end - closer.start;
      final use = isEmph ? ((olen >= 2 && clen >= 2) ? 2 : 1) : 2;
      final kind = switch (closer.char) {
        tilde => InlineKind.strikethrough,
        equals => InlineKind.highlight,
        _ => use == 2 ? InlineKind.strong : InlineKind.emphasis,
      };
      final os = opener.end - use, oe = opener.end;
      final cs = closer.start, ce = closer.start + use;
      final node = InlineNode(
        kind,
        r(os, ce),
        content: r(oe, cs),
        markers: [r(os, oe), r(cs, ce)],
        children: _finish(toks.sublist(found + 1, i)),
      );
      opener.end -= use;
      closer.start += use;
      toks.replaceRange(found + 1, i, [_Node(node)]);
      i = found + 2;
      bottoms.updateAll((_, v) => v > found ? found : v);
      if (closer.end <= closer.start) i++;
    }
  }

  static int _nesting(List<_Tok> toks) {
    var best = 0;
    for (final t in toks) {
      if (t is _Node) {
        final d = _emphasisDepth(t.node);
        if (d > best) best = d;
      }
    }
    return best;
  }

  static int _emphasisDepth(InlineNode n) {
    if (n.kind != InlineKind.emphasis &&
        n.kind != InlineKind.strong &&
        n.kind != InlineKind.strikethrough &&
        n.kind != InlineKind.highlight) {
      return 0;
    }
    var deepest = 0;
    for (final c in n.children) {
      final d = _emphasisDepth(c); // once per child: depth is capped, the tree isn't
      if (d > deepest) deepest = d;
    }
    return 1 + deepest;
  }

  /// Tokens to nodes; adjacent text and unused delimiters merge into one text node.
  List<InlineNode> _finish(List<_Tok> toks) {
    final out = <InlineNode>[];
    var ta = -1, tb = -1;
    void flush() {
      if (ta >= 0 && tb > ta) textWithEmails(out, ta, tb);
      ta = tb = -1;
    }

    void add(int a, int b) {
      if (b <= a) return;
      if (ta >= 0 && tb == a) {
        tb = b;
      } else {
        flush();
        ta = a;
        tb = b;
      }
    }

    for (final t in toks) {
      switch (t) {
        case _Text(:final start, :final end):
          add(start, end);
        case _Delim(:final start, :final end):
          add(start, end);
        case _Node(:final node):
          flush();
          out.add(node);
      }
    }
    flush();
    return out;
  }
}
