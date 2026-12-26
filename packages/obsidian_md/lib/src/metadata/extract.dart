import '../blocks/source_block.dart';
import '../blocks/split.dart';
import '../blocks/table.dart';
import '../chars.dart';
import '../inline/inline_node.dart';
import '../inline/inline_parser.dart';
import '../inline/link_refs.dart';
import '../source_range.dart';
import 'frontmatter.dart';
import 'note_metadata.dart';
import 'task_fields.dart';

/// Everything the index needs about a note, in one pass over its blocks. Pass [blocks] when
/// the caller already split [text] (the editor does).
NoteMetadata extractMetadata(String text, [List<SourceBlock>? blocks]) =>
    _Extractor(text).run(blocks ?? splitBlocks(text));

/// Where `plainText[plain]` (of [text]'s [NoteMetadata], as an unlinked mention's range) is
/// in [text]: when it lies in one stretch of text copied as it is; null inside a link's text,
/// code, math, a tag, across `**`, an escape or a line's quote marker.
SourceRange? plainRangeInSource(String text, SourceRange plain) {
  final e = _Extractor(text, track: true)..run(splitBlocks(text));
  for (final r in e._runs!) {
    if (plain.start >= r.plain && plain.end <= r.plain + r.length) {
      return SourceRange(r.source + plain.start - r.plain, r.source + plain.end - r.plain);
    }
  }
  return null;
}

/// Text copied as is into the plain text: `plain[plain, plain + length)` is
/// `source[source, source + length)`.
typedef _Run = ({int plain, int source, int length});

/// End of a heading's text in `s[start, end)`, before an optional closing `##` sequence.
int headingTextEnd(String s, int start, int end) {
  var e = trimEnd(s, start, end);
  var h = e;
  while (h > start && s.codeUnitAt(h - 1) == hash) {
    h--;
  }
  if (h < e && (h == start || isSpaceOrTab(s.codeUnitAt(h - 1)))) e = trimEnd(s, start, h);
  return e;
}

/// A heading's plain text, as the outline lists it and the index stores it: `s[start, end)`
/// is the line past its `#`s; syntax goes, links read as their display text.
String headingPlainText(String s, int start, int end) =>
    _Extractor(s)._text(parseInline(s, start, headingTextEnd(s, start, end)), collect: false);

/// Inline Markdown's plain text: `s[start, end)` with its syntax gone, links read as their
/// display text (a table's cell as a chart labels it).
String inlinePlainText(String s, int start, int end) =>
    _Extractor(s)._text(parseInline(s, start, end), collect: false);

/// The title part of a callout header's content (`[!tip]- Title` → `Title`), in `s`.
SourceRange calloutTitle(String s, int start, int end) {
  var p = s.indexOf(']', start);
  if (p < 0 || p >= end) return SourceRange.at(end);
  p++;
  if (p < end && (s.codeUnitAt(p) == plus || s.codeUnitAt(p) == minus)) p++;
  p = skipSpaces(s, p, end);
  return SourceRange(p, trimEnd(s, p, end));
}

final class _Extractor {
  _Extractor(this.s, {bool track = false}) : _runs = track ? [] : null;

  final String s;

  /// The plain text's stretches copied from the source, kept only by [plainRangeInSource].
  final List<_Run>? _runs;

  /// The plain text's length so far: its pieces joined by line breaks.
  int _plainLength = 0;
  List<Property> properties = const [];
  final tags = <String>[], aliases = <String>[], blockIds = <String>[];
  final headings = <HeadingInfo>[];
  final links = <LinkInfo>[];
  final tasks = <TaskInfo>[];
  final plain = <String>[];
  final _seenTags = <String>{};
  final _headingStack = <(int, String)>[];

  /// Indents of the open list items, for task depth; reset by other blocks at column 0.
  final _listColumns = <int>[];
  int _listQuote = 0;
  String? title;

  /// The note's link reference definitions: `[text][label]` reads as its text.
  LinkRefs _refs = LinkRefs.none;

  NoteMetadata run(List<SourceBlock> blocks) {
    _refs = LinkRefs.of(blocks);
    if (blocks.isNotEmpty && blocks.first.kind == BlockKind.frontmatter) {
      properties = parseFrontmatter(blocks.first.source, 0);
    }
    for (final key in const ['tags', 'tag']) {
      _values(key).forEach(_addTag);
    }
    for (final key in const ['aliases', 'alias']) {
      for (final a in _values(key)) {
        if (!aliases.contains(a)) aliases.add(a);
      }
    }
    var offset = 0, line = 0;
    for (final b in blocks) {
      _block(b, offset, line);
      offset += b.source.length;
      line += '\n'.allMatches(b.source).length;
    }
    final plainText = plain.join('\n');
    return NoteMetadata(
      title: title,
      properties: properties,
      tags: tags,
      aliases: aliases,
      headings: headings,
      links: links,
      tasks: tasks,
      blockIds: blockIds,
      plainText: plainText,
      wordCount: plainText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length,
    );
  }

  List<String> _values(String key) {
    final v = NoteMetadata(properties: properties).property(key);
    final items = switch (v) {
      ListValue(:final items) => items,
      TextValue(:final text) => text.split(','),
      _ => const <String>[],
    };
    return [
      for (final i in items)
        if (i.trim().isNotEmpty) i.trim(),
    ];
  }

  void _addTag(String raw) {
    var t = raw.trim();
    if (t.startsWith('#')) t = t.substring(1);
    if (t.isNotEmpty && _seenTags.add(t.toLowerCase())) tags.add(t);
  }

  void _block(SourceBlock b, int at, int line) {
    final start = at + b.prefixLength, end = at + b.contentEnd;
    final depth = _listDepth(b);
    switch (b.kind) {
      case BlockKind.heading:
        final runs = <_Run>[];
        final text = _text(
          parseInline(s, start, headingTextEnd(s, start, end), false, _refs),
          collect: true,
          runs: runs,
        );
        headings.add(HeadingInfo(b.headingLevel, text, SourceRange(at, end)));
        if (b.headingLevel == 1) title ??= text;
        while (_headingStack.isNotEmpty && _headingStack.last.$1 >= b.headingLevel) {
          _headingStack.removeLast();
        }
        _headingStack.add((b.headingLevel, text));
        _addPlain(text, runs);
      case BlockKind.paragraph ||
          BlockKind.quote ||
          BlockKind.bullet ||
          BlockKind.ordered ||
          BlockKind.footnote:
        if (_refs.defines(b)) {
          _definition(b, at);
        } else {
          _addText(parseInline(s, start, end, true, _refs));
        }
      case BlockKind.calloutHeader:
        final t = calloutTitle(s, start, end);
        _addText(parseInline(s, t.start, t.end, false, _refs));
      case BlockKind.task:
        final nodes = parseInline(s, start, end, true, _refs);
        _addText(nodes);
        tasks.add(_task(b, nodes, at, line, depth));
      case BlockKind.table:
        final t = parseTable(b)!;
        for (final row in [t.header, ...t.rows]) {
          final cells = <String>[];
          final runs = <_Run>[];
          var length = 0;
          for (final c in row.cells) {
            if (cells.isNotEmpty) length++; // the space between cells
            final cellRuns = <_Run>[];
            final text = _text(
              parseInline(s, at + c.start, at + c.end, false, _refs),
              collect: true,
              runs: cellRuns,
            );
            for (final r in cellRuns) {
              runs.add((plain: length + r.plain, source: r.source, length: r.length));
            }
            cells.add(text);
            length += text.length;
          }
          _addPlain(cells.join(' '), runs);
        }
      case BlockKind.html:
        for (final l in b.innerLines()) {
          _addText(parseInline(s, at + l.start, at + l.end));
        }
      case BlockKind.code || BlockKind.math:
        _addPlain(_rawBody(b));
      case BlockKind.frontmatter || BlockKind.comment || BlockKind.rule || BlockKind.blank:
        break;
    }
  }

  /// Depth of a list item under the open items (and records it as open): it is a child of the
  /// last one whose text column it reaches ([SourceBlock.itemColumn]). 0 for other blocks,
  /// which close the open items when they start at column 0.
  int _listDepth(SourceBlock b) {
    if (b.kind == BlockKind.blank || b.outerIndent > 0) return 0; // a block in an item keeps it open
    if (b.quoteLevel != _listQuote) {
      _listColumns.clear();
      _listQuote = b.quoteLevel;
    }
    final isItem = b.kind == BlockKind.bullet || b.kind == BlockKind.ordered || b.kind == BlockKind.task;
    if (!isItem) {
      if (b.indent == 0) _listColumns.clear();
      return 0;
    }
    while (_listColumns.isNotEmpty && b.indent < _listColumns.last) {
      _listColumns.removeLast();
    }
    _listColumns.add(b.itemColumn);
    return _listColumns.length - 1;
  }

  TaskInfo _task(SourceBlock b, List<InlineNode> nodes, int at, int line, int depth) {
    final fields = parseTaskFields(_text(nodes, collect: false));
    final box = at + b.prefix.lastIndexOf('[') + 1;
    final boxLength = isLeadSurrogate(s.codeUnitAt(box)) ? 2 : 1;
    return TaskInfo(
      state: b.taskState!,
      text: fields.text,
      line: line,
      checkboxRange: SourceRange(box, box + boxLength),
      range: SourceRange(at, at + b.contentEnd),
      due: fields.due,
      scheduled: fields.scheduled,
      start: fields.start,
      completed: fields.completed,
      priority: fields.priority,
      tags: [
        for (final n in nodes.expand((n) => n.walk))
          if (n.kind == InlineKind.tag) n.name!,
      ],
      headingPath: [for (final h in _headingStack) h.$2],
      depth: depth,
    );
  }

  /// Code or math without fences / `$$`, quote markers dropped.
  String _rawBody(SourceBlock b) {
    final lines = [for (final r in b.innerLines()) r.of(b.source)];
    if (b.kind == BlockKind.code) {
      if (!b.isFenced) return lines.map((l) => l.trim()).join('\n').trim();
      return lines.skip(1).take(b.closed ? lines.length - 2 : 0).join('\n');
    }
    final body = lines.join('\n').trim();
    return body.substring(2, body.length >= 4 ? body.length - 2 : 2).trim();
  }

  /// [piece] as the plain text's next line (an empty one adds nothing); [runs] are its
  /// stretches copied from the source, from its start.
  void _addPlain(String piece, [List<_Run> runs = const []]) {
    if (piece.isEmpty) return;
    final at = plain.isEmpty ? 0 : _plainLength + 1;
    plain.add(piece);
    _plainLength = at + piece.length;
    _runs?.addAll([for (final r in runs) (plain: at + r.plain, source: r.source, length: r.length)]);
  }

  /// The plain text of [nodes] (collecting their tags, links and ids) as the next line.
  void _addText(List<InlineNode> nodes) {
    final runs = <_Run>[];
    _addPlain(_text(nodes, collect: true, runs: runs), runs);
  }

  /// Plain text of inline nodes; with [collect] also records tags, links and block ids. With
  /// [runs] (while tracking), adds the stretches of plain text copied from the source.
  String _text(List<InlineNode> nodes, {required bool collect, List<_Run>? runs}) {
    final out = StringBuffer();
    final track = _runs != null ? runs : null;
    var inLink = false; // a link's text can't take a link
    void go(InlineNode n) {
      switch (n.kind) {
        case InlineKind.text:
          final r = n.content ?? n.range;
          if (track != null && !inLink && r.length > 0) {
            final last = track.lastOrNull;
            // Text split into nodes (a `*` that opens nothing) is still one stretch.
            if (last != null &&
                last.plain + last.length == out.length &&
                last.source + last.length == r.start) {
              track.last = (plain: last.plain, source: last.source, length: last.length + r.length);
            } else {
              track.add((plain: out.length, source: r.start, length: r.length));
            }
          }
          out.write(r.of(s));
        case InlineKind.code || InlineKind.math:
          out.write((n.content ?? n.range).of(s));
        case InlineKind.link || InlineKind.image:
          final outer = inLink;
          inLink = true;
          n.children.forEach(go);
          inLink = outer;
          if (collect) _markdownLink(n);
        case InlineKind.wikiLink:
          final t = n.target!;
          out.write(t.alias ?? _display(t));
          if (collect) _wikiLink(n, embed: false);
        case InlineKind.embed:
          if (collect) _wikiLink(n, embed: true);
        case InlineKind.tag:
          out.write('#${n.name}');
          if (collect) _addTag(n.name!);
        case InlineKind.footnoteRef:
          if (n.name == null) n.children.forEach(go);
        case InlineKind.comment || InlineKind.html:
          break;
        case InlineKind.autolink:
          out.write(n.url);
        case InlineKind.entity:
          out.write(n.name);
        case InlineKind.blockId:
          if (collect) blockIds.add(n.name!);
        case InlineKind.emphasis || InlineKind.strong || InlineKind.strikethrough || InlineKind.highlight:
          n.children.forEach(go);
      }
    }

    nodes.forEach(go);
    return out.toString();
  }

  static String _display(WikiTarget t) =>
      t.heading == null ? t.target : '${t.target.isEmpty ? '' : '${t.target} > '}${t.heading}';

  void _wikiLink(InlineNode n, {required bool embed}) {
    final st = n.range.start + (embed ? 3 : 2), end = n.range.end - 2;
    var e = st;
    while (e < end) {
      final c = s.codeUnitAt(e);
      if (c == hash || c == pipe || (c == backslash && e + 1 < end && s.codeUnitAt(e + 1) == pipe)) {
        break;
      }
      e++;
    }
    final a = skipSpaces(s, st, e);
    links.add(
      LinkInfo(
        embed ? LinkKind.embed : LinkKind.wikiLink,
        n.target!,
        n.range,
        SourceRange(a, trimEnd(s, a, e)),
      ),
    );
  }

  /// Markdown links and images that point into the vault (relative paths). A reference link's
  /// definition is the link (its destination is where a rename changes it).
  void _markdownLink(InlineNode n) {
    if (n.name != null) return;
    var ds = n.markers[1].start + 2; // after `](`
    while (ds < s.length && isWhitespace(s.codeUnitAt(ds))) {
      ds++;
    }
    if (ds < s.length && s.codeUnitAt(ds) == lt) ds++;
    _vaultLink(n.url!, n.range, ds);
  }

  /// A link reference definition (`[label]: Notes/Foo.md`) pointing into the vault: its
  /// destination's line.
  void _definition(SourceBlock b, int at) {
    final d = _refs.destinationOn(b);
    if (d == null) return;
    _vaultLink(d.url, SourceRange(at + b.prefixLength, at + b.contentEnd), at + d.range.start);
  }

  /// A link to [dest] over [range], its path starting at [ds], when it points into the vault.
  void _vaultLink(String dest, SourceRange range, int ds) {
    final lower = dest.toLowerCase();
    if (dest.isEmpty ||
        dest.startsWith('#') ||
        lower.contains('://') ||
        lower.startsWith('mailto:') ||
        lower.startsWith('data:')) {
      return;
    }
    final hashAt = dest.indexOf('#');
    final pathLength = hashAt < 0 ? dest.length : hashAt;
    var target = _decode(dest.substring(0, pathLength));
    if (target.toLowerCase().endsWith('.md')) target = target.substring(0, target.length - 3);
    final fragment = hashAt < 0 ? '' : _decode(dest.substring(hashAt + 1));
    links.add(
      LinkInfo(
        LinkKind.markdown,
        WikiTarget(target, heading: fragment.isEmpty ? null : fragment),
        range,
        SourceRange(ds, ds + pathLength),
      ),
    );
  }

  static String _decode(String s) {
    try {
      return Uri.decodeComponent(s);
    } on ArgumentError {
      return s;
    } on FormatException {
      return s;
    }
  }
}
