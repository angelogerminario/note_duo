import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// [text] with the parts a search matched ([matches], UTF-16 ranges into it) in semibold and
/// the foreground color: a search result's title or the text around its match. Ranges out of
/// order or past the end are skipped; line breaks show as spaces.
class MatchedText extends StatelessWidget {
  const MatchedText(
    this.text, {
    super.key,
    this.matches = const [],
    this.style,
    this.maxLines = 1,
    this.keepColor = false,
  });

  final String text;
  final List<(int, int)> matches;
  final TextStyle? style;
  final int maxLines;

  /// The matched parts keep the row's color (a red row's), only semibold.
  final bool keepColor;

  /// Where [query] is in [text], any case, every time.
  static List<(int, int)> find(String text, String query) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    return [
      for (final m in RegExp(RegExp.escape(q), caseSensitive: false, unicode: true).allMatches(text))
        (m.start, m.end),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shown = text.replaceAll('\n', ' ');
    final strong = TextStyle(
      fontWeight: FontWeight.w600,
      color: keepColor ? null : context.theme.colors.foreground,
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final (start, end) in matches) {
      if (start < at || end > shown.length || end <= start) continue;
      spans
        ..add(TextSpan(text: shown.substring(at, start)))
        ..add(TextSpan(text: shown.substring(start, end), style: strong));
      at = end;
    }
    spans.add(TextSpan(text: shown.substring(at)));
    return Text.rich(
      TextSpan(children: spans),
      style: style,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
