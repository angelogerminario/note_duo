import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../design/design.dart';

/// The board's colors and sizes, all from the theme (CANVAS.md §2). Sizes are canvas points: they
/// scale with the zoom.
@immutable
class CanvasPalette {
  /// [board]: what the board is drawn on, when not the theme's background (a paper canvas's
  /// page: arrows' labels sit on it).
  CanvasPalette.of(BuildContext context, {Color? board}) : this._(context.tokens, board);
  const CanvasPalette._(this._t, this._board);

  final DuoTokens _t;
  final Color? _board;

  /// A white page: paper's own white, whatever the theme.
  static const white = Color(0xFFFFFFFF);

  /// A cream page (CANVAS.md §4 "Paper"), the light tone of old paper.
  static const cream = Color(0xFFF8F2E4);

  static const cardBorderWidth = 1.5;
  static const edgeWidth = 2.0;

  FColors get _c => _t.forui.colors;

  /// A corner of [radius] at the theme's roundness (Appearance › Corners), in canvas points.
  Radius corner(double radius) => _t.cornerAt(radius);
  Color get board => _board ?? _c.background;
  Color get card => _c.card;
  Color get text => _c.foreground;
  Color get dim => _c.mutedForeground;
  Color get accent => _c.primary;

  /// An uncolored card's outline: readable on the board in both modes (card and board are
  /// the same white, or near-black).
  Color get cardBorder => text.withValues(alpha: _t.isDark ? 0.34 : 0.24);

  /// Arrows and group frames without a color of their own.
  Color get line => dim;
  Color get gridDot => dim.withValues(alpha: _t.isDark ? 0.35 : 0.3);

  /// A canvas color: a preset (red, orange, yellow, green, cyan, purple) or `#RRGGBB`; null
  /// for none or an unreadable value.
  Color? color(CanvasColor? color) {
    if (color == null) return null;
    final named = _t.named;
    if (color.preset case final n?) {
      return [named.red, named.orange, named.yellow, named.green, named.cyan, named.purple][n - 1];
    }
    if (color.rgb case final rgb?) return Color(0xFF000000 | rgb);
    return null;
  }

  /// Ink in the default color follows the theme's text color.
  Color ink(CanvasColor? color) => this.color(color) ?? text;

  /// A colored card's background: the card surface lightly tinted.
  Color tint(Color color) => Color.alphaBlend(color.withValues(alpha: _t.isDark ? 0.16 : 0.1), card);

  /// A card's title strip: its color a little stronger than the card's tint, or without one a
  /// faint grey on the card.
  Color strip(Color? color) => Color.alphaBlend(
    color == null
        ? text.withValues(alpha: _t.isDark ? 0.08 : 0.05)
        : color.withValues(alpha: _t.isDark ? 0.32 : 0.22),
    card,
  );

  @override
  bool operator ==(Object other) =>
      other is CanvasPalette &&
      other._t.forui == _t.forui &&
      other._t.roundness == _t.roundness &&
      other._board == _board;
  @override
  int get hashCode => Object.hash(_t.forui, _t.roundness, _board);
}
