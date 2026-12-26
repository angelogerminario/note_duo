import 'package:flutter/widgets.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';

/// Which of [lines] are shown as written, not as Markdown: code between fences and the properties at
/// a note's top, in either version.
List<bool> rawLines(List<ChangedLine> lines) {
  final before = _Fences(), after = _Fences();
  return [
    for (final line in lines)
      () {
        final old = line.side(after: false), now = line.side(after: true);
        final inOld = old != null && before.takes('${old.before}${_words(old)}');
        final inNow = now != null && after.takes('${now.after}${_words(now)}');
        return inOld || inNow;
      }(),
  ];
}

String _words(ChangedLine line) => line.pieces.map((p) => p.text).join();

/// One version read from its top: whether each line is code or a property.
class _Fences {
  static final _fence = RegExp(r'^\s*(?:>\s?)*\s*(```+|~~~+)');

  var _first = true, _properties = false;
  String? _open;

  bool takes(String line) {
    final first = _first;
    _first = false;
    if (first && line.trimRight() == '---') return _properties = true;
    if (_properties) {
      if (line.trimRight() == '---') _properties = false;
      return true;
    }
    final mark = _fence.firstMatch(line)?.group(1);
    if (_open case final open?) {
      if (mark != null && mark.startsWith(open)) _open = null;
      return true;
    }
    if (mark == null) return false;
    _open = mark;
    return true;
  }
}

/// A line of two versions compared, its Markdown marker drawn (a heading's size, a to-do's box, a
/// bullet) unless [raw]. The words that came are green and underlined, those that went red and
/// struck through; in [tint] (one side of a conflict: `line.side`), its own words are in that colour
/// and underlined.
class ChangedLineText extends StatelessWidget {
  const ChangedLineText(this.line, {super.key, this.raw = false, this.tint, this.after = true});

  final ChangedLine line;
  final bool raw;
  final Color? tint;

  /// With [tint]: which version's side this is.
  final bool after;

  static final _heading = RegExp(r'^\s*(#{1,6})[ \t]+$');
  static final _todo = RegExp(r'^(\s*(?:>[ \t]?)*\s*)[-*+][ \t]+\[(.)\][ \t]+$');
  static final _bullet = RegExp(r'^(\s*)[-*+][ \t]+$');

  @override
  Widget build(BuildContext context) {
    final before = line.before, now = line.after;
    final changed = line.markerChanged;
    // One version's own marker, or the one both have.
    final marker = (tint != null ? (after ? now : before) : now ?? before) ?? '';
    final size = _heading.firstMatch(marker)?.group(1)?.length;
    final text = context.text;
    final TextStyle style;
    if (raw) {
      style = text.mono.copyWith(height: 1.5);
    } else {
      style = switch (size) {
        null => text.sm.copyWith(height: 1.6),
        1 => text.heading.copyWith(height: 1.4),
        2 => text.md.semiBold.copyWith(height: 1.5),
        _ => text.sm.semiBold.copyWith(height: 1.6),
      };
    }
    final spans = <InlineSpan>[
      if (tint != null)
        ..._marker(
          context,
          marker,
          style,
          changed ? (after ? TextChangeKind.added : TextChangeKind.removed) : null,
        )
      else if (changed) ...[
        _words(context, _seen(before!), TextChangeKind.removed),
        _words(context, _seen(now!), TextChangeKind.added),
      ] else
        ..._marker(context, marker, style, null),
      for (final piece in line.pieces) _words(context, piece.text, piece.kind),
      // A line with nothing on it that came or went.
      if (line.pieces.isEmpty && (line.kind == TextChangeKind.added || line.kind == TextChangeKind.removed))
        _words(context, '¶', line.kind),
    ];
    if (spans.isEmpty) return SizedBox(height: context.tokens.gap);
    return Text.rich(TextSpan(children: spans), style: style);
  }

  /// The marker as a reader sees it; in the words' colour when only this version has it ([kind]).
  List<InlineSpan> _marker(BuildContext context, String marker, TextStyle style, TextChangeKind? kind) {
    if (marker.isEmpty) return const [];
    if (raw) return [TextSpan(text: marker)];
    if (_todo.firstMatch(marker) case final todo?) {
      final done = todo.group(2) != ' ';
      return [
        TextSpan(text: todo.group(1)),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: ColoredBox(
            color: kind == null ? const Color(0x00000000) : _tint(context, kind),
            child: Icon(
              done ? FLucideIcons.squareCheck : FLucideIcons.square,
              size: style.fontSize! * 1.15,
              semanticLabel: done ? 'Done' : 'To do',
            ),
          ),
        ),
        const TextSpan(text: ' '),
      ];
    }
    if (kind != null) return [_words(context, _seen(marker), kind)];
    if (_heading.hasMatch(marker)) return const [];
    if (_bullet.firstMatch(marker) case final bullet?) return [TextSpan(text: '${bullet.group(1)}•  ')];
    return [TextSpan(text: marker)];
  }

  /// A marker that changed, its spaces to be seen where it is nothing else.
  static String _seen(String marker) =>
      marker.trim().isEmpty ? marker.replaceAll(' ', '·').replaceAll('\t', '→') : '${marker.trimRight()} ';

  TextSpan _words(BuildContext context, String words, TextChangeKind kind) {
    if (kind == TextChangeKind.same || words.isEmpty) return TextSpan(text: words);
    final added = kind == TextChangeKind.added;
    final struck = tint == null && !added;
    return TextSpan(
      text: words,
      semanticsLabel: tint != null ? null : '${added ? 'added' : 'removed'}: $words, ',
      style: TextStyle(
        backgroundColor: _tint(context, kind),
        decoration: struck ? TextDecoration.lineThrough : TextDecoration.underline,
        decorationColor: _color(context, kind),
      ),
    );
  }

  Color _color(BuildContext context, TextChangeKind kind) =>
      tint ?? (kind == TextChangeKind.added ? context.tokens.named.green : context.tokens.named.red);

  Color _tint(BuildContext context, TextChangeKind kind) =>
      _color(context, kind).withValues(alpha: context.tokens.isDark ? 0.26 : 0.16);
}
