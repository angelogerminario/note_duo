import 'dart:math' as math;

import 'color_slots.dart';
import 'oklch.dart';
import 'theme_doc.dart' show ThemeBrightness;

/// How far text stands from its page (Appearance › Contrast).
enum ThemeContrast { soft, normal, high }

/// What a built-in theme sets beside its colours: the highlight's hue, how strong the eight hues
/// are, how much of the accent the open tab and the page's bar take (the app's own when null).
final class ThemeTraits {
  const ThemeTraits({this.markHue = 92, this.vivid = 1, this.barTint});

  final double markHue, vivid;
  final double? barTint;
}

/// A theme's colours worked out: all of [ColorSlots.all] and [ColorSlots.worked], and which of the
/// colours it was given had to move to be read.
typedef DerivedColors = ({Map<String, int> colors, Set<String> mended});

/// Every colour of a theme in [brightness] from the few it was [given], by their [ColorSlots] keys:
/// `background`, `foreground` and `primary` at least (the default theme's stand in), the rest taken
/// where it is given and can be used, else worked out in OKLCH. What can't be read is moved until it
/// can: the engine mends when drawing, never in the file. The rules: internal DESIGN §2.
///
/// [exact] are colours set by hand: the rest is worked out from them, and they stay as they are.
/// With [trusted] (a built-in, a theme this engine wrote) strong grounds are taken as meant.
DerivedColors deriveTheme(
  Map<String, int> given,
  ThemeBrightness brightness, {
  Map<String, int> exact = const {},
  ThemeTraits traits = const ThemeTraits(),
  ThemeContrast contrast = ThemeContrast.normal,
  bool trusted = false,
}) => _Derivation({...given, ...exact}, brightness, exact, traits, contrast, trusted).run();

class _Derivation {
  _Derivation(this.given, this.brightness, this.exact, this.traits, this.contrast, this.trusted);

  final Map<String, int> given, exact;
  final ThemeBrightness brightness;
  final bool trusted;
  final ThemeTraits traits;
  final ThemeContrast contrast;

  final out = <String, int>{};
  final mended = <String>{};

  late final int page = overColor(
    given['background'] ?? (brightness == ThemeBrightness.dark ? 0xFF1C1E23 : 0xFFFFFFFF),
    0xFFFFFFFF,
  );

  /// Whether the page is dark, whichever mode it is for: a theme may have a night page by day.
  late final bool dark = !_isLight(page);
  late final int text;
  late final int raised;
  late final int sunk;
  late final int hover;
  late final int accent;
  late final int frame;

  /// Towards the text: darker on a light ground, lighter on a dark one.
  static bool _isLight(int c) => Oklch.of(c).l > 0.6;
  int _up(int c, double d) {
    final o = Oklch.of(c);
    return o.withL(o.l + (_isLight(c) ? -d : d)).toArgb();
  }

  /// A ground [d] nearer the text than [c]; further from it where no text could be read there.
  int _ground(int c, double d) {
    final near = _up(c, d);
    if (math.max(contrastOf(0xFFFFFFFF, near), contrastOf(0xFF000000, near)) >= 9) return near;
    final o = Oklch.of(c);
    return o.withL(o.l + (_isLight(c) ? d : -d)).toArgb();
  }

  /// [c] moved [amount] of the way in lightness to [ground].
  int _towards(int c, int ground, double amount) {
    final o = Oklch.of(c);
    return o.withL(o.l + (Oklch.of(ground).l - o.l) * amount).toArgb();
  }

  /// The colour given as [key] over [ground], if it is.
  int? _own(String key, [int? ground]) => switch (given[key]) {
    final c? => overColor(c, ground ?? page),
    null => null,
  };

  /// The colour given as [key], or [made]; moved until it can be read on [grounds].
  int _read(String key, int made, List<int> grounds, double want) {
    final own = _own(key), c = reach(own ?? made, grounds, want);
    if (own != null && c != own) mended.add(key);
    return c;
  }

  /// A quiet ground given as [key], where it is one: near [by]'s lightness and nearly as grey.
  int? _quiet(String key, int by) {
    final own = _own(key, by);
    if (own == null || trusted || exact.containsKey(key)) return own;
    final a = Oklch.of(own), b = Oklch.of(by);
    return (a.l - b.l).abs() <= 0.12 && (a.c - b.c).abs() <= 0.04 ? own : null;
  }

  double get _lines => switch (contrast) {
    ThemeContrast.soft => 0.75,
    ThemeContrast.normal => 1,
    ThemeContrast.high => 1.6,
  };

  DerivedColors run() {
    _grounds();
    _texts();
    _frame();
    _bar();
    _note();
    _terminal();
    out.addAll(exact);
    return (colors: out, mended: mended.difference(exact.keys.toSet()));
  }

  void _grounds() {
    final pageLight = _isLight(page);
    // A page with no hue of its own takes the frame's for its greys.
    final f = Oklch.of(_own('sidebar') ?? page), p = Oklch.of(page);
    int hued(int c) => Oklch.of(c).c >= 0.002 ? c : Oklch(Oklch.of(c).l, math.min(f.c, 0.02), f.h).toArgb();

    int line(String key, double light, double dark) {
      final own = _own(key);
      if (own == null) return hued(_up(page, (pageLight ? light : dark) * _lines));
      if (_lines == 1) return own;
      final o = Oklch.of(own);
      return o.withL(p.l + (o.l - p.l) * _lines).toArgb();
    }

    raised = _own('popover') ?? _own('card') ?? (pageLight ? page : _ground(page, 0.04));
    sunk = _quiet('muted', page) ?? hued(_ground(page, pageLight ? 0.03 : 0.035));
    hover =
        _quiet('accent', raised) ??
        _quiet('secondary', raised) ??
        hued(_ground(raised, pageLight ? 0.045 : 0.05));
    out
      ..['background'] = page
      ..['popover'] = raised
      ..['card'] = _own('card') ?? raised
      ..['muted'] = sunk
      ..['accent'] = hover
      ..['secondary'] = _quiet('secondary', raised) ?? hover
      ..['border'] = line('border', 0.085, 0.10)
      ..['input'] = line('input', 0.15, 0.17);
  }

  void _texts() {
    final grounds = [page, raised, out['card']!, sunk];
    final want = contrast == ThemeContrast.high ? 12.0 : 8.0;
    final read = _read('foreground', dark ? 0xFFE3E5EA : 0xFF1B1F27, grounds, want);
    text = contrast == ThemeContrast.soft ? reach(_towards(read, page, 0.12), grounds, 7) : read;
    final quiet = contrast == ThemeContrast.high ? 7.0 : 4.5;
    final onHover = [...grounds, hover, out['secondary']!];
    accent = _own('primary') ?? (dark ? 0xFF7EA2F5 : 0xFF2F5FD0);
    final muted = _read('mutedForeground', _towards(text, page, 0.34), onHover, quiet);
    final red = _hue(27, 'destructive');
    out
      ..['foreground'] = text
      ..['mutedForeground'] = muted
      ..['faint'] = reach(_towards(text, page, 0.5), grounds, 3)
      ..['primary'] = accent
      ..['primaryForeground'] = _onFill('primaryForeground', accent)
      ..['ring'] = reach(_own('ring') ?? accent, [page, raised], 3)
      ..['destructive'] = red
      ..['destructiveForeground'] = _onFill('destructiveForeground', red);
    for (final (key, ground) in [
      ('cardForeground', out['card']!),
      ('popoverForeground', raised),
      ('accentForeground', hover),
      ('secondaryForeground', out['secondary']!),
    ]) {
      final own = _own(key);
      // Text on a ground that wasn't taken isn't either.
      final taken = own != null && (trusted || contrastOf(own, ground) >= 7);
      out[key] = reach(taken ? own : text, [ground], contrast == ThemeContrast.high ? 12 : 7);
    }
  }

  /// The text given for [fill] where it can be read, else one that can.
  int _onFill(String key, int fill) {
    final own = _own(key, fill);
    if (own != null && contrastOf(own, fill) >= 4.5) return own;
    if (own != null) mended.add(key);
    return inkOn(fill);
  }

  /// One of the eight hues, for text on the page, on the quiet ground and on its own tint.
  int _hue(double hue, [String? key]) {
    final own = key == null ? null : _own(key);
    final made = dark
        ? Oklch(0.78, 0.125 * traits.vivid, hue).toArgb()
        : Oklch(0.54, 0.14 * traits.vivid, hue).toArgb();
    final c = reachOn(own ?? made, (c) => [page, sunk, overColor(c, page, dark ? 0.13 : 0.09)], 4.5);
    if (own != null && c != own) mended.add(key!);
    return c;
  }

  void _frame() {
    final p = Oklch.of(page);
    var own = _own('sidebar');
    if (own != null && !trusted && !exact.containsKey('sidebar')) {
      final line = _own('sidebarBorder', own);
      final apart = (Oklch.of(own).l - p.l).abs() >= 0.02;
      if (!apart && (line == null || contrastOf(line, own) < 1.15)) own = null;
    }
    // Worked out: a shade darker than the page, by day and by night; lighter than a black one.
    frame = own ?? p.withL(p.l < 0.08 ? p.l + 0.1 : p.l - (dark ? 0.035 : 0.03)).toArgb();
    final light = _isLight(frame);
    final accent = _own('sidebarPrimary', frame) ?? this.accent;
    // The open row is tinted in the accent, more quietly than the open tab, and less where no text
    // could be read on it.
    int tint(double t) {
      final row = overColor(accent, frame, t);
      final read = math.max(contrastOf(0xFF000000, row), contrastOf(0xFFFFFFFF, row)) >= 7;
      return read || t < 0.01 ? row : tint(t * 0.7);
    }

    final row = _quiet('sidebarAccent', frame) ?? tint(light ? 0.13 : 0.2);
    final lit = reach(accent, [frame, row], 3);
    final line = _own('sidebarBorder', frame);
    // On a frame that is dark by day (or light by night) the page's cards and fields would be holes in it.
    final card = light == _isLight(out['card']!) ? out['card']! : _up(frame, 0.05);
    final frameText = _read('sidebarForeground', text, [
      frame,
      card,
    ], contrast == ThemeContrast.high ? 12 : 7);
    out
      ..['sidebar'] = frame
      ..['frameCard'] = card
      ..['frameField'] = light == _isLight(out['card']!) ? out['input']! : _up(frame, 0.17)
      ..['sidebarForeground'] = frameText
      ..['sidebarAccent'] = row
      ..['sidebarAccentForeground'] = reach(_own('sidebarAccentForeground', row) ?? frameText, [
        row,
      ], contrast == ThemeContrast.high ? 12 : 7)
      ..['sidebarBorder'] = line ?? _up(frame, 0.07 * _lines)
      ..['sidebarPrimary'] = lit
      ..['sidebarPrimaryForeground'] = _onFill('sidebarPrimaryForeground', lit)
      ..['sidebarRing'] = reach(_own('sidebarRing', frame) ?? lit, [frame], 3)
      ..['frameHover'] = _ground(frame, light ? 0.035 : (Oklch.of(frame).l < 0.08 ? 0.2 : 0.045))
      ..['frameMuted'] = reach(_towards(frameText, frame, 0.32), [
        frame,
        row,
        card,
      ], contrast == ThemeContrast.high ? 7 : 4.5);
  }

  void _bar() {
    final bar = _own('activeTab') ?? _barOf(traits.barTint ?? (dark ? 0.30 : 0.16));
    final idle = _own('idleTab') ?? sunk;
    final rest = _own('tab', frame) ?? overColor(out['sidebarPrimary']!, frame, dark ? 0.14 : 0.07);
    final onBar = [bar, idle, overColor(idle, page, 0.5)];
    final onTab = [rest, frame];
    out
      ..['tab'] = rest
      ..['activeTab'] = bar
      ..['idleTab'] = idle
      ..['tabEdge'] = _own('tabEdge') ?? overColor(accent, page, 0.45)
      ..['barText'] = reach(text, onBar, 6)
      ..['barMuted'] = reach(out['mutedForeground']!, onBar, 4.5)
      ..['barAccent'] = reach(accent, onBar, 3)
      ..['tabMuted'] = reach(out['frameMuted']!, onTab, 4.5)
      ..['dropTarget'] = given['dropTarget'] ?? _faded(accent, 0.15)
      ..['dropZone'] = given['dropZone'] ?? _faded(accent, 0.1)
      ..['dropZoneEdge'] = given['dropZoneEdge'] ?? _faded(accent, 0.5)
      ..['overlay'] = given['overlay'] ?? (dark ? 0x7A000000 : 0x33000000)
      ..['scrim'] = given['scrim'] ?? 0x47000000
      ..['shade'] = given['shade'] ?? 0x21000000;
  }

  /// The accent over the page by [tint]; less of it where text could no longer be read.
  int _barOf(double tint) {
    final bar = overColor(accent, page, tint);
    final read = contrastOf(reach(text, [bar], 6), bar) >= 6;
    return read || tint < 0.02 ? bar : _barOf(tint / 2);
  }

  static int _faded(int c, double alpha) => (alpha * 255).round() << 24 | (c & 0xFFFFFF);

  static const _canvasHues = [('red', 27.0), ('orange', 55.0), ('yellow', 88.0), ('green', 150.0)];

  void _note() {
    final tag = overColor(accent, page, dark ? 0.18 : 0.10);
    final red = out['destructive']!;
    final hues = {
      for (final (i, (name, h)) in [..._canvasHues, ('cyan', 222.0), ('purple', 303.0)].indexed)
        name: _hue(h, 'canvas.${i + 1}'),
      'teal': _hue(185, 'callout.tip'),
      'blue': _hue(256, 'callout.note'),
    };
    if (!given.containsKey('canvas.1')) hues['red'] = given.containsKey('destructive') ? _hue(27) : red;
    for (final MapEntry(:key, :value) in hues.entries) {
      out['hue.$key'] = value;
    }
    out
      ..['tag'] = tag
      ..['selection'] = reach(overColor(accent, page, dark ? 0.26 : 0.20), [text], 4.5)
      ..['link'] = _read('link', accent, [page, raised, tag], contrast == ThemeContrast.high ? 7 : 4.5)
      ..['highlight'] = _mark();
    for (final type in ColorSlots.calloutTypes) {
      final key = 'callout.$type';
      final hue = hues[ColorSlots.calloutHues[type]] ?? out['mutedForeground']!;
      out[key] = switch (type) {
        'quote' => _read(key, hue, [page, sunk], 4.5),
        _ => given.containsKey(key) ? _hue(0, key) : hue,
      };
    }
    for (final (i, name) in ColorSlots.canvasHues.indexed) {
      out['canvas.${i + 1}'] = hues[name]!;
    }
    for (final (i, name) in ColorSlots.chartHues.indexed) {
      out[ColorSlots.charts[i]] = _own(ColorSlots.charts[i]) ?? hues[name]!;
    }
    for (final MapEntry(:key, :value) in ColorSlots.codeHues.entries) {
      out[key] = _read(key, hues[value]!, [page, sunk], 4.5);
    }
  }

  /// Behind highlighted text, which must stay readable on it.
  int _mark() {
    final own = _own('highlight');
    if (own != null && contrastOf(text, own) >= 4.5) return own;
    if (own != null) mended.add('highlight');
    final made = dark ? Oklch(0.43, 0.085, traits.markHue) : Oklch(0.92, 0.115, traits.markHue);
    return reach(made.toArgb(), [text], 4.5);
  }

  void _terminal() {
    final faint = out['faint']!, muted = out['mutedForeground']!;
    int hue(String name) => out['hue.$name']!;
    final made = [
      dark ? out['input']! : text, hue('red'), hue('green'), hue('yellow'), //
      hue('blue'), hue('purple'), hue('cyan'), dark ? text : muted,
    ];
    for (final (i, key) in ColorSlots.terminal.indexed) {
      out[key] =
          given[key] ??
          switch (i) {
            < 8 => made[i],
            8 => faint,
            15 => dark ? 0xFFFFFFFF : faint,
            _ => _brighter(made[i - 8]),
          };
    }
  }

  /// Further from the page, so never harder to read than its plain twin.
  int _brighter(int c) {
    final o = Oklch.of(c);
    return o.withL(o.l + (dark ? 0.06 : -0.06)).toArgb();
  }
}
