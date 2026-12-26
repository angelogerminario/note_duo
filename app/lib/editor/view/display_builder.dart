import 'package:flutter/widgets.dart';

import '../../design/text_marks.dart';
import '../model/editor_link.dart';
import 'block_display.dart';

/// A part of a block's field text replaced by a widget (a task field's badge): one display unit.
typedef Replacement = ({int from, int to, Widget widget});

/// Builds a [BlockDisplay] from a block's field text, left to right (internal EDITOR §2): ranges
/// drawn as text, hidden (markers away from the caret), or replaced by a widget. Keeps the map
/// between display and field offsets, the IME's composing underline, and the links drawn. The
/// spaces beside a badge have no line through or under them (a done task's strike is its words').
class DisplayBuilder {
  DisplayBuilder(this.text, this.style, {this.composing, List<Replacement> replacements = const []})
    : _replacements = replacements;

  /// The block's field text.
  final String text;
  final TextStyle style;
  final FieldRange? composing;
  final List<Replacement> _replacements;
  final _emitted = <int>{};

  final _children = <InlineSpan>[];
  final _segments = <_Segment>[];
  final _links = <EditorLink>[];
  final _marks = <MarkedRange>[];
  var _display = 0;
  var _at = 0;

  /// A link drawn over `[from, to)` (field offsets).
  void link(int from, int to, LinkTarget target) => _links.add(EditorLink(from, to, target));

  /// A mark's box (a tag's pill, code's outline) starts at [at], with room in it before its text
  /// when [room] (a space the caret and the source know nothing of). Gives where, for [markEnd].
  int markStart(int at, {TextStyle? room}) {
    _fill(at);
    final from = _display;
    if (room != null) _pad(at, room, _Kind.leading);
    return from;
  }

  /// The box begun at [from] (a [markStart]) ends at [at], with [room] after its text.
  void markEnd(int from, int at, TextMark mark, double fontSize, {TextStyle? room}) {
    _fill(at);
    if (room != null) _pad(at, room, _Kind.trailing);
    if (_display > from) _marks.add(MarkedRange(from, _display, mark, fontSize));
  }

  /// A space that doesn't break the line, no part of the source.
  void _pad(int at, TextStyle style, _Kind kind) {
    _children.add(
      TextSpan(
        text: '\u00A0',
        style: style.copyWith(decoration: TextDecoration.none),
      ),
    );
    _segments.add(_Segment(_display, at, at, kind));
    _display += 1;
  }

  /// `[from, to)` drawn in [style] (task fields inside become their badges).
  void draw(int from, int to, TextStyle style) {
    _fill(from);
    if (from < _at) from = _at;
    for (final (i, r) in _replacements.indexed) {
      if (r.from >= to || r.to <= from) continue;
      _plain(from, r.from.clamp(from, to), style);
      if (_emitted.add(i)) _widget(r);
      from = r.to.clamp(from, to);
    }
    _plain(from, to, style);
  }

  /// `[from, to)` drawn as [widget] (inline math): one display unit.
  void widget(int from, int to, Widget widget) {
    _fill(from);
    if (from < _at || to <= from) return;
    _widget((from: from, to: to, widget: widget));
  }

  /// `[from, to)` drawn as [shown] in [style] (an entity's character): one unit, the caret
  /// before or after it.
  void shown(int from, int to, String shown, TextStyle style) {
    _fill(from);
    if (from < _at || to <= from || shown.isEmpty) return;
    _children.add(TextSpan(text: shown, style: style));
    _segments.add(_Segment(_display, from, to, _Kind.widget, shown.length));
    _display += shown.length;
    _at = to;
  }

  /// `[from, to)` drawn as a line break (a table cell's `<br>`): one display unit.
  void lineBreak(int from, int to) {
    _fill(from);
    if (from < _at || to <= from) return;
    _children.add(const TextSpan(text: '\n'));
    _segments.add(_Segment(_display, from, to, _Kind.widget));
    _display += 1;
    _at = to;
  }

  /// A line break after what was drawn up to [at] (the caret's cell's `<br>`, its tag shown):
  /// the caret at [at] stands on the next line, as it does where the tag is hidden. [soft]: only
  /// a place the line may break (a zero-width space: the tag doesn't hold on to the word before
  /// it, which would widen its column).
  void breakAfter(int at, {bool soft = false}) {
    _fill(at);
    _children.add(TextSpan(text: soft ? '\u200B' : '\n'));
    _segments.add(_Segment(_display, at, at, _Kind.lineBreak));
    _display += 1;
  }

  /// `[from, to)` not drawn: a marker away from the caret.
  void hidden(int from, int to) {
    _fill(from);
    if (from < _at) from = _at;
    if (to <= from) return;
    _segments.add(_Segment(_display, from, to, _Kind.hidden));
    _at = to;
  }

  BlockDisplay build() {
    _fill(text.length);
    final segments = List.of(_segments);
    final total = _display;
    final length = text.length;

    int toField(int d) {
      if (d >= total) return length;
      for (final s in segments) {
        switch (s.kind) {
          case _Kind.hidden:
            continue;
          case _Kind.text when d <= s.display + s.to - s.from:
            return s.from + (d - s.display).clamp(0, s.to - s.from);
          case _Kind.widget when d <= s.display + s.width:
            return d == s.display ? s.from : s.to;
          case _Kind.lineBreak || _Kind.leading || _Kind.trailing when d <= s.display + 1:
            return s.from;
          default:
            continue;
        }
      }
      return length;
    }

    int toDisplay(int f) {
      for (var i = 0; i < segments.length; i++) {
        final s = segments[i];
        if (f > s.to) continue;
        // The end of a line a break follows: on the next line; of a mark: after its room.
        final next = i + 1 < segments.length ? segments[i + 1] : null;
        if (f == s.to && next != null && next.after && next.from == f && s != next) {
          continue;
        }
        if (f < s.from) return s.display;
        return switch (s.kind) {
          _Kind.text => s.display + f - s.from,
          _Kind.hidden => s.display,
          _Kind.widget => f - s.from < s.to - f ? s.display : s.display + s.width,
          _Kind.lineBreak || _Kind.trailing => s.display + 1,
          _Kind.leading => s.display,
        };
      }
      return total;
    }

    return BlockDisplay(
      TextSpan(style: style, children: _children),
      toField,
      toDisplay,
      links: List.unmodifiable(_links),
      marks: List.unmodifiable(_marks),
    );
  }

  /// Text the caller skipped is drawn plain, so the segments cover the whole field.
  void _fill(int to) {
    if (to > _at) draw(_at, to, style);
  }

  void _plain(int from, int to, TextStyle style) {
    if (to <= from) return;
    final c = composing;
    if (c != null && c.from < to && c.to > from && c.to > c.from) {
      final a = c.from.clamp(from, to), z = c.to.clamp(from, to);
      _run(from, a, style);
      _run(a, z, style.copyWith(decoration: _underlined(style.decoration)));
      _run(z, to, style);
    } else {
      _run(from, to, style);
    }
    _segments.add(_Segment(_display, from, to, _Kind.text));
    _display += to - from;
    _at = to;
  }

  void _run(int from, int to, TextStyle style) {
    if (to <= from) return;
    final decorated = style.decoration != null && style.decoration != TextDecoration.none;
    if (_replacements.isEmpty || !decorated) return _span(from, to, style);
    var a = from, z = to;
    if (_replacements.any((r) => r.to == from)) {
      while (a < to && _isSpace(a)) {
        a++;
      }
    }
    if (_replacements.any((r) => r.from == to)) {
      while (z > a && _isSpace(z - 1)) {
        z--;
      }
    }
    final bare = style.copyWith(decoration: TextDecoration.none);
    _span(from, a, bare);
    _span(a, z, style);
    _span(z, to, bare);
  }

  void _span(int from, int to, TextStyle style) {
    if (to > from) _children.add(TextSpan(text: text.substring(from, to), style: style));
  }

  bool _isSpace(int at) => text.codeUnitAt(at) == 0x20 || text.codeUnitAt(at) == 0x09;

  void _widget(Replacement r) {
    _children.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: r.widget));
    _segments.add(_Segment(_display, r.from, r.to, _Kind.widget));
    _display += 1;
    _at = r.to;
  }

  static TextDecoration _underlined(TextDecoration? d) =>
      d == null ? TextDecoration.underline : TextDecoration.combine([d, TextDecoration.underline]);
}

/// What a segment draws; [leading] and [trailing]: the room inside a mark's box.
enum _Kind { text, hidden, widget, lineBreak, leading, trailing }

class _Segment {
  const _Segment(this.display, this.from, this.to, this.kind, [this.width = 1]);
  final int display, from, to;
  final _Kind kind;

  /// Display units a widget takes: 1, or a shown text's length.
  final int width;

  /// Drawn after a place of the source that comes after it.
  bool get after => kind == _Kind.lineBreak || kind == _Kind.trailing;
}
