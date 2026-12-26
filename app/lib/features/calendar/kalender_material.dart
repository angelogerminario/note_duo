// kalender (internal 723) draws with Flutter's Material library: this is the one place the app
// gives it Material, a theme made from forui's colours and the app's type (the app has no other
// Material, internal 257). Anything of kalender's goes under a [KalenderMaterial].
// ignore: deprecated_member_use, depend_on_referenced_packages
import 'package:flutter/material.dart' show Brightness, ColorScheme, Material, MaterialType, Theme, ThemeData;
import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// [child] (kalender's views) on a see-through Material in a theme of forui's colours.
class KalenderMaterial extends StatelessWidget {
  const KalenderMaterial({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: _theme(context),
    child: Material(type: MaterialType.transparency, child: child),
  );

  /// Material's theme from forui's colours and the app's type.
  static ThemeData _theme(BuildContext context) {
    final colors = context.theme.colors;
    return ThemeData(
      brightness: colors.brightness,
      fontFamily: context.text.md.fontFamily,
      colorScheme: ColorScheme(
        brightness: colors.brightness == Brightness.dark ? Brightness.dark : Brightness.light,
        primary: colors.primary,
        onPrimary: colors.primaryForeground,
        secondary: colors.secondary,
        onSecondary: colors.secondaryForeground,
        error: colors.destructive,
        onError: colors.destructiveForeground,
        surface: colors.background,
        onSurface: colors.foreground,
        onSurfaceVariant: colors.mutedForeground,
        outline: colors.border,
        outlineVariant: colors.border,
        surfaceContainerHighest: colors.muted,
        primaryContainer: colors.secondary,
        onPrimaryContainer: colors.foreground,
      ),
    );
  }
}
