import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:theme_files/theme_files.dart';

/// The note's styles made for each tokens (one per theme on screen): made once, not on each use.
final _made = Expando<EditorTextStyles>('editor styles');

/// The note's text styles in the tokens' theme (`context.tokens.editor`).
extension EditorTokens on DuoTokens {
  EditorTextStyles get editor => _made[this] ??= EditorTextStyles(forui, look: look);
}

/// The editor's text styles (internal FORUI L11; the theme's note text, internal
/// 1026): the body is forui's `body.md` (16 on the Mac, 18 with touch sizes) in the theme's note
/// font, times its text size, with its line height; headings step down from the body
/// ([headingSteps] times it), times the heading size, in the heading weight (H1 200 heavier), the
/// text's or the accent's colour; line height 1.3 for headings. The note's own name stays over
/// them ([titleSize]). Code in the theme's code font at 0.9 of the body. The fonts are the
/// theme's in forui's brightness (dark mode can name its own); with a theme's letter
/// spacing, the text has it and headings a tight one (shadcn/ui's `tracking-tight`: 0.025 em
/// less), code none.
@immutable
class EditorTextStyles {
  factory EditorTextStyles(FThemeData theme, {ThemeDoc? look}) {
    final text = look?.text ?? const ThemeText();
    final fonts = look?.fontsIn(
      theme.colors.brightness == Brightness.dark ? ThemeBrightness.dark : ThemeBrightness.light,
    );
    final tracking = look?.tracking;
    double? spacing(double size, {bool heading = false}) =>
        tracking == null ? null : (tracking + (heading ? titleTracking : 0)) * size;
    final bodySize = theme.typography.body.md.fontSize! * (text.size ?? 1);
    final body = theme.typography.body.md.copyWith(
      fontFamily: fontFamily(fonts?.note, DefaultFonts.sans),
      fontSize: bodySize,
      letterSpacing: spacing(bodySize),
      fontWeight: FontWeight.w400,
      height: text.lineHeight ?? 1.6,
      color: theme.colors.foreground,
    );
    final weight = text.headingWeight ?? 500;
    final headingColor = text.headingColor == HeadingColor.accent
        ? theme.colors.primary
        : theme.colors.foreground;
    final headingSizes = [for (final step in headingSteps) bodySize * step * (text.headingSize ?? 1)];
    return EditorTextStyles._(
      body: body,
      mono: TextStyle(
        fontFamily: fontFamily(fonts?.code, DefaultFonts.mono),
        fontFeatures: DefaultFonts.monoFeatures,
        fontSize: body.fontSize! * 0.9,
        height: text.lineHeight ?? 1.6,
        color: theme.colors.foreground,
      ),
      headings: [
        for (final (i, size) in headingSizes.indexed)
          body.copyWith(
            fontSize: size,
            letterSpacing: spacing(size, heading: true),
            fontWeight: FontWeight.values[((i == 0 ? weight + 200 : weight).clamp(100, 900) ~/ 100) - 1],
            height: 1.3,
            color: headingColor,
          ),
      ],
      titleSize: math.max(_title * (text.size ?? 1), headingSizes.first * 1.1),
    );
  }

  const EditorTextStyles._({
    required this.body,
    required this.mono,
    required this.headings,
    required this.titleSize,
  });

  /// H1…H6 as parts of the body's size.
  static const headingSteps = [1.6, 1.35, 1.2, 1.1, 1.0, 1.0];

  /// The note's name at the theme's own text size, in points.
  static const _title = 32.0;

  final TextStyle body;
  final TextStyle mono;

  /// H1…H6 (index 0 = H1).
  final List<TextStyle> headings;

  /// The size of the note's name over its text: it follows the note's text size and stays larger
  /// than an H1 whatever the heading size.
  final double titleSize;

  /// The style of heading [level] (1–6).
  TextStyle heading(int level) => headings[(level - 1).clamp(0, headings.length - 1)];
}
