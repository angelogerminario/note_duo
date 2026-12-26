import 'dart:ui' show Color;

/// The markers of what find found, the same in every theme: bright behind dark words and light ones
/// (a theme's own yellow and orange are for text, too dark in a light one). See through by who draws them.
abstract final class FoundColors {
  /// Every match but the one shown.
  static const other = Color(0xFFFFD60A);

  /// The one shown.
  static const shown = Color(0xFFFF9500);
}
