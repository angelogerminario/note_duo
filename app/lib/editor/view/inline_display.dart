import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/text_marks.dart';
import '../../renderers/math_view.dart';
import '../model/editor_link.dart';
import 'display_builder.dart';
import 'editor_styles.dart';

/// The widget an embed node is drawn as; null keeps it a link.
typedef EmbedBuilder = Widget? Function(InlineNode node);

/// Whether nothing in the vault answers to a link.
typedef MissingLink = bool Function(LinkTarget target);

/// Draws a line's inline Markdown (internal EDITOR §2, internal PARITY M1/M8–M11): away from the caret the
/// markers (`**`, `[[…|`, `](url)`, an escape's `\`) are hidden and `%% comments %%` with them, an entity
/// (`&amp;`) shows its character; on the caret's block ([active]) every character shows and markers are
/// dimmed. Links, wikilinks, tags and URLs are recorded on the builder for taps.
class InlineDisplay {
  InlineDisplay(
    this._b,
    this._e, {
    required this.active,
    this.embed,
    this.breaks = false,
    this.under,
    this.footnote,
    this.scaler = TextScaler.noScaling,
    this.missing,
    this.hovered,
  });

  final DisplayBuilder _b;
  final EditorStyles _e;
  final bool active;

  /// `<br>` breaks the line (a table cell's text: its only way to have lines).
  final bool breaks;

  /// Draws an embed (`![[…]]`, `![](…)`) away from the caret; without it (a preview, an
  /// embedded note) an embed is a link.
  final EmbedBuilder? embed;

  /// On the caret's block, where the embeds' cards go: drawn under its source (as away from
  /// the caret, so the line doesn't shrink when the caret comes in).
  final List<Widget>? under;

  /// The footnote a mark stands for: it shows its number.
  final Footnote? Function(InlineNode mark)? footnote;

  /// The text's scaling: how far raised text goes up follows it.
  final TextScaler scaler;

  /// Whether a link's note isn't there yet: it is paler, over a dashed line.
  final MissingLink? missing;

  /// The link under the mouse, in the text's offsets: underlined.
  final EditorLink? hovered;

  /// Open tags of the safe HTML subset (`<kbd>`, `<u>`, `<mark>`…), innermost last.
  final _html = <_OpenTag>[];

  void draw(List<InlineNode> nodes, TextStyle style) {
    for (final n in nodes) {
      _node(n, style);
    }
    if (nodes.isNotEmpty) _closeTags(0, nodes.last.range.end); // a tag left open: to the end
  }

  void _node(InlineNode n, TextStyle style) {
    final r = n.range;
    switch (n.kind) {
      // An escape (`\*`) is text with its backslash a marker.
      case InlineKind.text when n.markers.isEmpty:
        return _text(r.start, r.end, style);
      // A character reference (`&amp;`): the character it stands for away from the caret,
      // dimmed on it (internal 1147).
      case InlineKind.entity when !active:
        return _b.shown(r.start, r.end, n.name!, _withHtml(style));
      case InlineKind.entity:
        return _text(r.start, r.end, style.copyWith(color: _e.dim));
      case InlineKind.comment when !active:
        return _b.hidden(r.start, r.end);
      case InlineKind.blockId:
        return _text(r.start, r.end, style.copyWith(color: _e.dim));
      case InlineKind.html when breaks && n.name == 'br':
        if (!active) return _b.lineBreak(r.start, r.end);
        _b.breakAfter(r.start, soft: true);
        _marker(r.start, r.end, style);
        return _b.breakAfter(r.end);
      case InlineKind.html:
        return _tag(n.name ?? '', r, style);
      case InlineKind.math when !active && n.markers.length == 2:
        final tex = _b.text.substring(n.markers.first.end, n.markers.last.start);
        final fallback = style.copyWith(color: _e.dim);
        return _b.widget(r.start, r.end, MathView(tex: tex, style: style, fallback: fallback));
      case InlineKind.footnoteRef when footnote != null:
        final note = footnote!(n);
        if (note == null) break;
        _b.link(r.start, r.end, FootnoteLinkTarget(note));
        if (!active) {
          final mark = _shifted(_withHtml(style).copyWith(color: _e.accent), up: true);
          return _b.shown(r.start, r.end, '${note.number}', mark);
        }
      case InlineKind.embed || InlineKind.image when embed != null && (!active || under != null):
        if (embed!(n) case final w?) {
          if (!active) return _b.widget(r.start, r.end, w);
          under!.add(w);
        }
      default:
    }
    final target = linkTargetOf(n);
    if (target != null) _b.link(r.start, r.end, target);
    final inner = _linkStyle(target, r, _styleOf(n, style));
    final mark = _markOf(n.kind);
    final room = mark == TextMark.highlight ? null : style;
    final box = mark == null ? null : _b.markStart(r.start, room: room);
    var at = r.start;
    for (final m in n.markers) {
      _fill(at, m.start, inner, n.children);
      _marker(m.start, m.end, inner);
      at = m.end;
    }
    _fill(at, r.end, inner, n.children);
    if (box != null) _b.markEnd(box, r.end, mark!, _size(inner), room: room);
  }

  /// [style] of the link to [target] at [r]: one to a note not there yet is paler and dashed; a
  /// real one has a line while the mouse is on it (a tag's pill says enough).
  TextStyle _linkStyle(LinkTarget? target, SourceRange r, TextStyle style) {
    if (target == null || target is TagLinkTarget) return style;
    final line = _combine(style.decoration, TextDecoration.underline);
    if (missing?.call(target) ?? false) {
      return style.copyWith(
        color: _e.faint,
        decoration: line,
        decorationStyle: TextDecorationStyle.dashed,
      );
    }
    if (hovered?.from != r.start || hovered?.to != r.end) return style;
    return style.copyWith(decoration: line);
  }

  static TextMark? _markOf(InlineKind kind) => switch (kind) {
    InlineKind.highlight => TextMark.highlight,
    InlineKind.tag => TextMark.tag,
    InlineKind.code => TextMark.code,
    _ => null,
  };

  double _size(TextStyle style) => style.fontSize ?? _e.body.fontSize ?? 16;

  /// `[from, to)` of a node between its markers: its children (plain text between them), or
  /// its text when it has none.
  void _fill(int from, int to, TextStyle style, List<InlineNode> children) {
    if (to <= from) return;
    for (final c in children) {
      if (c.range.end <= from || c.range.start >= to) continue;
      _text(from, c.range.start, style);
      _node(c, style);
      from = c.range.end;
    }
    _text(from, to, style);
  }

  void _marker(int from, int to, TextStyle style) {
    if (to <= from) return;
    if (active) return _b.draw(from, to, style.copyWith(color: _e.dim));
    _b.hidden(from, to);
  }

  void _text(int from, int to, TextStyle style) {
    if (to > from) _b.draw(from, to, _withHtml(style));
  }

  /// An HTML tag at [r]: what follows an opening one has its look ([_withHtml]) and its mark's
  /// box until its closing one.
  void _tag(String name, SourceRange r, TextStyle style) {
    if (name.startsWith('/')) {
      final i = _html.lastIndexWhere((t) => t.name == name.substring(1));
      if (i >= 0) _closeTags(i, r.start);
      return _marker(r.start, r.end, style);
    }
    _marker(r.start, r.end, style);
    final mark = switch (name) {
      'kbd' => TextMark.key,
      'mark' => TextMark.highlight,
      _ => null,
    };
    final room = mark == TextMark.key ? style : null;
    _html.add((
      name: name,
      mark: mark,
      box: mark == null ? 0 : _b.markStart(r.end, room: room),
      room: room,
      style: style,
    ));
  }

  /// Closes the tags open from the [i]th on, their marks' boxes ending at [at].
  void _closeTags(int i, int at) {
    while (_html.length > i) {
      final size = _size(_withHtml(_html.last.style));
      final t = _html.removeLast();
      if (t.mark case final mark?) _b.markEnd(t.box, at, mark, size, room: t.room);
    }
  }

  TextStyle _withHtml(TextStyle style) {
    for (final tag in _html) {
      style = switch (tag.name) {
        'kbd' => _code(style),
        'u' => style.copyWith(decoration: _combine(style.decoration, TextDecoration.underline)),
        'sub' || 'sup' when active => style.copyWith(fontSize: _smaller(style)),
        'sub' || 'sup' => _shifted(style, up: tag.name == 'sup'),
        _ => style,
      };
    }
    return style;
  }

  /// The style of a node's content.
  TextStyle _styleOf(InlineNode n, TextStyle s) => switch (n.kind) {
    InlineKind.strong => s.copyWith(fontWeight: FontWeight.w700),
    InlineKind.emphasis => s.copyWith(fontStyle: FontStyle.italic),
    InlineKind.strikethrough => s.copyWith(decoration: _combine(s.decoration, TextDecoration.lineThrough)),
    InlineKind.code => _code(s),
    InlineKind.math => s.copyWith(fontStyle: FontStyle.italic, color: _e.accent),
    InlineKind.link ||
    InlineKind.wikiLink ||
    InlineKind.embed ||
    InlineKind.image ||
    InlineKind.autolink => s.copyWith(color: _e.link),
    InlineKind.tag => s.copyWith(color: _e.link, fontSize: _size(s) * 0.9),
    InlineKind.footnoteRef when n.name != null => s.copyWith(color: _e.accent, fontSize: _smaller(s)),
    InlineKind.footnoteRef || InlineKind.comment => s.copyWith(color: _e.dim),
    _ => s,
  };

  /// Code's font and size beside [s] (0.9 of it, as a code block's to the text).
  TextStyle _code(TextStyle s) => s.copyWith(
    fontFamily: _e.mono.fontFamily,
    fontFeatures: _e.mono.fontFeatures,
    fontSize: _size(s) * 0.9,
  );

  /// [s] small and above ([up]) or under its line: drawn by its shadow, so only the ink moves and
  /// the letters keep their place for the caret, the selection and taps. (A span can't be shifted
  /// but as a widget, which has no letters to stand between.)
  TextStyle _shifted(TextStyle s, {required bool up}) {
    final size = _size(s);
    final ink = s.color ?? _e.body.color!;
    return s.copyWith(
      fontSize: size * 0.67,
      color: ink.withValues(alpha: 0),
      decorationColor: ink,
      shadows: [Shadow(color: ink, offset: Offset(0, scaler.scale(size) * (up ? -0.38 : 0.2)))],
    );
  }

  double? _smaller(TextStyle s) => s.fontSize == null ? null : s.fontSize! * 0.75;

  static TextDecoration _combine(TextDecoration? a, TextDecoration b) =>
      a == null || a == TextDecoration.none ? b : TextDecoration.combine([a, b]);
}

/// An HTML tag not closed yet: its mark and where its box begins ([DisplayBuilder.markStart]), and
/// the style it was opened in.
typedef _OpenTag = ({String name, TextMark? mark, int box, TextStyle? room, TextStyle style});
