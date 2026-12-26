import 'dart:math' as math;

// Colours as the theme engine works with them: OKLCH (even steps of lightness, a hue that stays
// itself) and WCAG's contrast. A colour is `0xAARRGGBB`, as everywhere in this package.

/// A colour in OKLCH: lightness 0–1, chroma (0 grey, about 0.3 the strongest), hue in degrees.
final class Oklch {
  const Oklch(this.l, this.c, this.h);

  factory Oklch.of(int argb) {
    double linear(int byte) {
      final v = byte / 255;
      return v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    final r = linear(argb >> 16 & 0xFF), g = linear(argb >> 8 & 0xFF), b = linear(argb & 0xFF);
    double root(double v) => math.pow(v, 1 / 3).toDouble();
    final l = root(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final m = root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final s = root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    final ca = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
    final cb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
    final chroma = math.sqrt(ca * ca + cb * cb);
    return Oklch(
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      chroma < 0.0005 ? 0 : chroma,
      chroma < 0.0005 ? 0 : (math.atan2(cb, ca) * 180 / math.pi) % 360,
    );
  }

  final double l, c, h;

  Oklch withL(double l) => Oklch(l.clamp(0.0, 1.0), c, h);

  /// The nearest sRGB colour, opaque: one out of its reach keeps its lightness and hue and gives up
  /// chroma until it fits.
  int toArgb() {
    final light = l.clamp(0.0, 1.0);
    if (_fits(_linear(light, c, h))) return _pack(_linear(light, c, h));
    var low = 0.0, high = c;
    for (var i = 0; i < 24; i++) {
      final mid = (low + high) / 2;
      _fits(_linear(light, mid, h)) ? low = mid : high = mid;
    }
    return _pack(_linear(light, low, h));
  }

  static (double, double, double) _linear(double l, double c, double h) {
    final hue = h * math.pi / 180;
    final ca = c * math.cos(hue), cb = c * math.sin(hue);
    double cube(double v) => v * v * v;
    final x = cube(l + 0.3963377774 * ca + 0.2158037573 * cb);
    final y = cube(l - 0.1055613458 * ca - 0.0638541728 * cb);
    final z = cube(l - 0.0894841775 * ca - 1.2914855480 * cb);
    return (
      4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z,
      -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
      -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z,
    );
  }

  static bool _fits((double, double, double) rgb) {
    bool inside(double v) => v >= -0.0005 && v <= 1.0005;
    return inside(rgb.$1) && inside(rgb.$2) && inside(rgb.$3);
  }

  static int _pack((double, double, double) rgb) {
    int byte(double x) {
      final v = x.clamp(0.0, 1.0);
      return ((v <= 0.0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - 0.055) * 255).round();
    }

    return 0xFF000000 | byte(rgb.$1) << 16 | byte(rgb.$2) << 8 | byte(rgb.$3);
  }
}

/// WCAG's relative luminance of [argb], its alpha left out.
double luminanceOf(int argb) {
  double linear(int byte) {
    final v = byte / 255;
    return v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linear(argb >> 16 & 0xFF) +
      0.7152 * linear(argb >> 8 & 0xFF) +
      0.0722 * linear(argb & 0xFF);
}

/// WCAG's contrast of [a] and [b], 1 to 21: 4.5 is the least for text, 3 for a mark.
double contrastOf(int a, int b) {
  final x = luminanceOf(a), y = luminanceOf(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// [color] at [amount] over the opaque [ground], channel by channel; [color]'s own alpha counts too.
int overColor(int color, int ground, [double amount = 1]) {
  final a = amount * (color >>> 24 & 0xFF) / 255;
  int at(int shift) =>
      ((color >> shift & 0xFF) * a + (ground >> shift & 0xFF) * (1 - a)).round().clamp(0, 255) << shift;
  return 0xFF000000 | at(16) | at(8) | at(0);
}

/// [color] with its lightness moved, hue and chroma kept, until it has contrast [want] on each of
/// [grounds]; as it is when it has it already. Where none does, the best there is.
int reach(int color, List<int> grounds, double want) => reachOn(color, (_) => grounds, want);

/// [reach] where the grounds follow the colour (a callout's title on its own tint).
int reachOn(int color, List<int> Function(int color) groundsOf, double want) {
  double worst(int c) {
    var least = double.infinity;
    for (final g in groundsOf(c)) {
      least = math.min(least, contrastOf(c, g));
    }
    return least;
  }

  if (worst(color) >= want) return color;
  final grounds = groundsOf(color);
  final from = Oklch.of(color);
  final light = grounds.fold<double>(0, (sum, g) => sum + luminanceOf(g)) / grounds.length > 0.18;
  var best = color, bestContrast = worst(color);
  for (final step in light ? const [-0.005, 0.005] : const [0.005, -0.005]) {
    for (var l = from.l + step; l > -0.005 && l < 1.005; l += step) {
      final c = from.withL(l).toArgb(), has = worst(c);
      if (has >= want) return c;
      if (has > bestContrast) (best, bestContrast) = (c, has);
    }
  }
  return best;
}

/// Text on [fill]: white where it can be read, else a dark ink of the fill's own hue, else the better
/// of black and white.
int inkOn(int fill) {
  const white = 0xFFFFFFFF, black = 0xFF000000;
  if (contrastOf(white, fill) >= 4.5) return white;
  final ink = Oklch(0.2, 0.02, Oklch.of(fill).h).toArgb();
  if (contrastOf(ink, fill) >= 4.5) return ink;
  return contrastOf(black, fill) >= contrastOf(white, fill) ? black : white;
}
