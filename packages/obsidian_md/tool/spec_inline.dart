part of 'spec_html.dart';

/// Inline nodes drawn as `InlineDisplay` draws them.
extension on SpecHtml {
  void _inlines(String s, List<InlineNode> nodes) {
    for (final n in nodes) {
      _inline(s, n);
    }
  }

  void _inline(String s, InlineNode n) {
    final r = n.range;
    switch (n.kind) {
      case InlineKind.text when n.markers.isEmpty:
        _out.write(_esc(r.of(s)));
        return;
      case InlineKind.entity:
        _out.write(_esc(n.name!));
        return;
      case InlineKind.comment:
        syntax.add('%% comment');
        return;
      case InlineKind.blockId:
        syntax.add('^block-id');
        _out.write(_esc(r.of(s)));
        return;
      case InlineKind.html:
        // The safe subset: the tag takes effect.
        _out.write(r.of(s));
        return;
      case InlineKind.code:
        _out.write('<code>${_esc(n.content!.of(s))}</code>');
        return;
      case InlineKind.math:
        syntax.add(r'$ math');
        _out.write('<span class="math">${_esc(n.content!.of(s))}</span>');
        return;
      case InlineKind.image:
        final title = n.title == null ? '' : ' title="${_esc(n.title!)}"';
        _out.write('<img src="${_href(unescapeMarkdown(n.url ?? ''))}" alt="${_esc(_plain(s, n))}"$title />');
        return;
      case InlineKind.embed:
        syntax.add('embed');
        _out.write('<span class="embed">${_esc(r.of(s))}</span>');
        return;
      default:
    }
    final (open, close) = switch (n.kind) {
      InlineKind.emphasis => ('<em>', '</em>'),
      InlineKind.strong => ('<strong>', '</strong>'),
      InlineKind.strikethrough => ('<del>', '</del>'),
      InlineKind.highlight => ('<mark>', '</mark>'),
      InlineKind.link => (
        '<a href="${_href(unescapeMarkdown(n.url ?? ''))}"${n.title == null ? '' : ' title="${_esc(n.title!)}"'}>',
        '</a>',
      ),
      InlineKind.autolink => ('<a href="${_href(_autolinkUrl(n))}">', '</a>'),
      InlineKind.wikiLink => ('<a class="internal-link">', '</a>'),
      InlineKind.tag => ('<a class="tag">', '</a>'),
      InlineKind.footnoteRef => ('<sup class="footnote">', '</sup>'),
      _ => ('', ''),
    };
    switch (n.kind) {
      case InlineKind.highlight:
        syntax.add('==highlight==');
      case InlineKind.wikiLink:
        syntax.add('[[wikilink]]');
      case InlineKind.tag:
        syntax.add('#tag');
      case InlineKind.footnoteRef:
        syntax.add('footnote');
      case InlineKind.autolink when n.markers.isEmpty:
        syntax.add('bare URL');
      default:
    }
    _out.write(open);
    var at = r.start;
    for (final m in n.markers) {
      _fill(s, at, m.start, n.children);
      at = m.end;
    }
    _fill(s, at, r.end, n.children);
    _out.write(close);
  }

  /// `[from, to)` between a node's markers: its children, plain text between them.
  void _fill(String s, int from, int to, List<InlineNode> children) {
    if (to <= from) return;
    for (final c in children) {
      if (c.range.end <= from || c.range.start >= to) continue;
      _out.write(_esc(s.substring(from, c.range.start)));
      _inline(s, c);
      from = c.range.end;
    }
    _out.write(_esc(s.substring(from, to)));
  }

  /// What a tap opens (`linkTargetOf`).
  static String _autolinkUrl(InlineNode n) => autolinkHref(n.url ?? '');

  /// An image's alt text: its children's text without markup.
  String _plain(String s, InlineNode n) {
    final b = StringBuffer();
    void walk(InlineNode x) {
      if (x.kind == InlineKind.text && x.markers.isEmpty) return b.write(x.range.of(s));
      if (x.kind == InlineKind.entity) return b.write(x.name);
      var at = x.range.start;
      void fill(int from, int to) {
        for (final c in x.children) {
          if (c.range.end <= from || c.range.start >= to) continue;
          b.write(s.substring(from, c.range.start));
          walk(c);
          from = c.range.end;
        }
        if (to > from) b.write(s.substring(from, to));
      }

      for (final m in x.markers) {
        fill(at, m.start);
        at = m.end;
      }
      fill(at, x.range.end);
    }

    for (final c in n.children) {
      walk(c);
    }
    if (n.children.isEmpty && n.content != null) b.write(n.content!.of(s));
    return b.toString();
  }
}

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// cmark's href spelling (houdini's `HREF_SAFE`): these characters as they are, `&` and `'` as
/// entities, every other byte of the UTF-8 percent-encoded.
String _href(String url) {
  const safe = r'!#$%()*+,-./:;=?@_~';
  final b = StringBuffer();
  for (final byte in utf8.encode(url)) {
    final c = String.fromCharCode(byte);
    if (byte < 0x80 &&
        ((byte >= 0x30 && byte <= 0x39) ||
            (byte >= 0x41 && byte <= 0x5A) ||
            (byte >= 0x61 && byte <= 0x7A) ||
            safe.contains(c))) {
      b.write(c);
    } else if (c == '&') {
      b.write('&amp;');
    } else if (c == "'") {
      b.write('&#x27;');
    } else {
      b.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return b.toString();
}
