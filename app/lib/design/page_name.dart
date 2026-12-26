import 'package:flutter/widgets.dart';

import 'design.dart';

/// The name large at the top of a page, the same for a note, flashcards, a board and a tag.
TextStyle pageNameStyle(BuildContext context) {
  final size = context.tokens.editor.titleSize;
  return context.text.title.copyWith(
    // The note's own font: its name is the first line of it.
    fontFamily: context.tokens.editor.headings.first.fontFamily,
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.02 * size,
  );
}

/// Where that name starts, from the page's side and its top (under the status bar): a note's own place,
/// taken by every page that opens with its name.
({double side, double top}) pageNamePlace(BuildContext context) {
  final gap = context.tokens.gap;
  final compact = ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);
  return (side: context.tokens.pageStart, top: gap * (compact ? 1.5 : 2.5));
}
