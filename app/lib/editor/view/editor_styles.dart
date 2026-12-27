import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// Every look the editor uses, from forui's theme and the app's tokens (internal DESIGN §4, internal FORUI
/// L11): text styles from `context.tokens.editor`, colors from forui's.
@immutable
class EditorStyles {
  EditorStyles.of(BuildContext context) : this._(context.tokens, context.theme);

  EditorStyles._(DuoTokens tokens, FThemeData theme)
    : body = tokens.editor.body,
      mono = tokens.editor.mono,
      _headings = tokens.editor,
      accent = theme.colors.primary,
      link = tokens.link,
      dim = theme.colors.mutedForeground,
      faint = tokens.faint,
      codeBackground = theme.colors.muted,
      marks = TextMarkLooks(tokens),
      found = FoundColors.other.withValues(alpha: 0.4),
      foundCurrent = FoundColors.shown.withValues(alpha: 0.65),
      foundEdge = FoundColors.shown,
      foundCorner = tokens.cornerAt(3),
      rule = theme.colors.border,
      quoteBar = theme.colors.border,
      selection = tokens.selection,
      selectionOver = theme.colors.primary.withValues(alpha: 0.25),
      gap = tokens.gap,
      radius = theme.style.borderRadius.md.topLeft.x,
      shadow = tokens.revealShade,
      named = tokens.named,
      brightness = theme.colors.brightness;

  final TextStyle body, mono;
  final EditorTextStyles _headings;

  /// The caret, the checked boxes, math and footnote marks.
  final Color accent;

  /// Links, wikilinks, embeds, tags and bare URLs: the theme's link colour (the primary unless it
  /// has one).
  final Color link;

  /// Markers, prefixes shown on the caret's line, done tasks.
  final Color dim;

  /// A link to a note not there yet.
  final Color faint;

  /// Whole blocks' cards.
  final Color codeBackground;

  /// What is behind a highlight, a tag, inline code and a key.
  final TextMarkLooks marks;

  /// Find in this page: every match, and the one shown with the line round it.
  final Color found, foundCurrent, foundEdge;

  /// A match's corner (the theme's roundness).
  final Radius foundCorner;

  /// [selection] behind selected text, [selectionOver] over a block without any (it shows through).
  final Color rule, quoteBar, selection, selectionOver;

  /// Under the floating caret.
  final Color shadow;
  final NamedColors named;

  /// Light or dark: the theme's, which the keyboard follows too.
  final Brightness brightness;

  /// The token gap (8 × scaling): the unit of the editor's spacing.
  final double gap;

  /// Corner radius of the cards (whole blocks).
  final double radius;

  /// The page's side padding inside the scroll view.
  double get sidePadding => gap * 2.5;

  /// Horizontal space per column a line is indented by, where no list accounts for it.
  double get indentColumn => gap * 1.125;

  /// The least width of a list item's or task's gutter (its bullet, number or checkbox); a list
  /// with wider numbers has a wider one (`ListGutters`).
  double get gutterWidth => gap * 3.25;

  /// Between a list item's number and its text.
  double get numberGap => gap * 0.75;

  /// A numbered list's numbers: figures of one width, in the markers' colour.
  TextStyle get listNumber => body.copyWith(color: dim, fontFeatures: const [FontFeature.tabularFigures()]);

  /// A whole comment away from the caret: one quiet line.
  TextStyle get comment => body.copyWith(color: dim, fontSize: (body.fontSize ?? 16) * 0.85);

  // The page's vertical rhythm (which block gets what: `BlockSpacing`). An empty line is a part of
  // a line high, the same with the caret in it.

  /// An empty line, as a part of the text's line.
  static const blank = 0.6;

  /// The one between a heading and what it opens: a heading stays close to its text.
  static const blankUnderHeading = 0.25;

  /// The height of an empty line; also what stands for one between a card (a heading) and a line
  /// typed right against it.
  double blankLine(TextScaler scaler) =>
      lineHeight(body.copyWith(height: (body.height ?? 1.6) * blank), scaler);

  /// Between a task and the one over it, besides their lines' own room.
  double get taskGap => gap * 0.75;

  /// Over a heading, besides the line above it (more for H1 and H2), and under it.
  double headingTop(int level) => level <= 2 ? gap * 1.5 : gap;
  double get headingBottom => gap / 2;

  /// Over and under every card, inside its block: code, a callout, a table, an embed, properties, a
  /// formula, a diagram.
  double get cardSpace => gap * 0.75;

  /// Left padding inside a quote level, beside its bar.
  double get quoteIndent => gap * 1.5;
  double get quoteBarWidth => gap * 0.375;

  /// Inside a callout's card: forui's alert padding (16 × 12 at scale 1).
  EdgeInsets calloutPadding(({bool top, bool bottom, String type}) edges) =>
      EdgeInsets.fromLTRB(gap * 2, edges.top ? gap * 1.5 : 0, gap * 2, edges.bottom ? gap * 1.5 : 0);

  double get caretWidth => gap / 4;

  /// A bullet's dot.
  double get bulletSize => gap * 0.6;

  /// The height of a finger's tap target around a checkbox (Apple's minimum hit target, in
  /// points; the box itself is smaller).
  static const fingerTarget = 44.0;

  TextStyle heading(int level) => _headings.heading(level);

  /// The height of one line in [style] (the gutter's widgets centre on the first line):
  /// rounded to the pixel, as the text engine lays each line out (18 × 1.6 is 29, not 28.8).
  double lineHeight(TextStyle style, TextScaler scaler) => textLine(style, scaler).roundToDouble();

  /// The same not rounded, as high as the caret is in it.
  double textLine(TextStyle style, TextScaler scaler) =>
      scaler.scale(style.fontSize ?? 14) * (style.height ?? 1.6);
}

/// A `---` away from the caret: a 1 px line in the border colour across the column, centred in
/// [height] (a text line's in the editor, so the block keeps its place).
class ThematicBreak extends StatelessWidget {
  const ThematicBreak({super.key, required this.styles, required this.height});

  final EditorStyles styles;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Center(
      child: SizedBox(
        height: 1,
        width: double.infinity,
        child: ColoredBox(color: styles.rule),
      ),
    ),
  );
}
