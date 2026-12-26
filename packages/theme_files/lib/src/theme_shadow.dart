import 'hex_color.dart';

/// The shadow under raised things; [none] when its opacity is 0. Its sizes ([layers]) are made
/// from it.
final class ThemeShadow {
  const ThemeShadow({
    this.color = 0xFF000000,
    this.opacity = 0.05,
    this.blur = 2,
    this.spread = 0,
    this.x = 0,
    this.y = 1,
  });

  static const none = ThemeShadow(opacity: 0, blur: 0, y: 0);

  /// Opaque: the [opacity] is apart.
  final int color;
  final double opacity, blur, spread, x, y;

  bool get isNone => opacity <= 0;

  /// The app's own shadow (forui's, Tailwind's `shadow-xs`): its sizes are Tailwind's, as
  /// shadcn/ui's are without a theme's shadow.
  bool get isDefault => this == const ThemeShadow();

  /// The shadow of [size] as layers, the first one drawn first: Tailwind's for the app's own
  /// ([isDefault], [tailwindShadow]); else made from this:
  /// - 2xs, xs: this at half the opacity
  /// - sm, base, md, lg, xl: this, then a second layer as far across, down and blurred by the
  ///   size (1 and 2, 1 and 2, 2 and 4, 4 and 6, 8 and 10), its spread one less
  /// - 2xl: this at 2.5 times the opacity
  ///
  /// None for [none].
  List<ShadowLayer> layers(ShadowSize size) {
    if (isNone) return const [];
    if (isDefault) return tailwindShadow(size);
    ShadowLayer layer(double times, {double? y, double? blur, double spreadBy = 0}) => (
      color: color,
      alpha: double.parse((opacity * times).clamp(0, 1).toStringAsFixed(3)),
      x: x,
      y: y ?? this.y,
      blur: blur ?? this.blur,
      spread: spread + spreadBy,
    );
    final base = layer(1);
    return switch (size) {
      ShadowSize.xs2 || ShadowSize.xs => [layer(0.5)],
      ShadowSize.sm || ShadowSize.base => [base, layer(1, y: 1, blur: 2, spreadBy: -1)],
      ShadowSize.md => [base, layer(1, y: 2, blur: 4, spreadBy: -1)],
      ShadowSize.lg => [base, layer(1, y: 4, blur: 6, spreadBy: -1)],
      ShadowSize.xl => [base, layer(1, y: 8, blur: 10, spreadBy: -1)],
      ShadowSize.xl2 => [layer(2.5)],
    };
  }

  Object toJson() => isNone
      ? 'none'
      : {'blur': blur, 'color': hexOfArgb(color), 'opacity': opacity, 'spread': spread, 'x': x, 'y': y};

  static ThemeShadow? fromJson(Object? json) {
    if (json == 'none') return none;
    if (json is! Map) return null;
    double n(String key, double fallback) => switch (json[key]) {
      final num v => v.toDouble(),
      _ => fallback,
    };
    const d = ThemeShadow();
    return ThemeShadow(
      color: 0xFF000000 | (parseHexColor('${json['color']}') ?? d.color),
      opacity: n('opacity', d.opacity).clamp(0, 1),
      blur: n('blur', d.blur).clamp(0, 100),
      spread: n('spread', d.spread).clamp(-50, 50),
      x: n('x', d.x).clamp(-50, 50),
      y: n('y', d.y).clamp(-50, 50),
    );
  }

  @override
  bool operator ==(Object other) => other is ThemeShadow && '${other.toJson()}' == '${toJson()}';

  @override
  int get hashCode => '${toJson()}'.hashCode;
}

/// The shadow's sizes, the smallest first.
enum ShadowSize { xs2, xs, sm, base, md, lg, xl, xl2 }

/// Tailwind's shadow sizes (v4's `--shadow-2xs` … `--shadow-2xl`), black: shadcn/ui's
/// shadows without a theme's.
List<ShadowLayer> tailwindShadow(ShadowSize size) {
  ShadowLayer l(double y, double blur, double spread, double alpha) =>
      (color: 0xFF000000, alpha: alpha, x: 0, y: y, blur: blur, spread: spread);
  return switch (size) {
    ShadowSize.xs2 => [l(1, 0, 0, 0.05)],
    ShadowSize.xs => [l(1, 2, 0, 0.05)],
    ShadowSize.sm || ShadowSize.base => [l(1, 3, 0, 0.1), l(1, 2, -1, 0.1)],
    ShadowSize.md => [l(4, 6, -1, 0.1), l(2, 4, -2, 0.1)],
    ShadowSize.lg => [l(10, 15, -3, 0.1), l(4, 6, -4, 0.1)],
    ShadowSize.xl => [l(20, 25, -5, 0.1), l(8, 10, -6, 0.1)],
    ShadowSize.xl2 => [l(25, 50, -12, 0.25)],
  };
}

/// One layer of a shadow: its colour (opaque, `0xFFRRGGBB`) at its `alpha`, its offset, blur and
/// spread in points.
typedef ShadowLayer = ({int color, double alpha, double x, double y, double blur, double spread});

/// What titles' letter spacing is off the theme's own (`tracking`), in em.
const titleTracking = -0.025;
