/// The colours a theme sets, by their key in the file (FILE_FORMATS.md "The theme document").
abstract final class ColorSlots {
  /// The app's surfaces, text and controls
  /// (FILE_FORMATS.md "The theme document" says where each is used).
  static const app = [
    'background',
    'foreground',
    'card',
    'cardForeground',
    'popover',
    'popoverForeground',
    'primary',
    'primaryForeground',
    'secondary',
    'secondaryForeground',
    'muted',
    'mutedForeground',
    'accent',
    'accentForeground',
    'destructive',
    'destructiveForeground',
    'border',
    'input',
    'ring',
    'sidebar',
    'sidebarForeground',
    'sidebarPrimary',
    'sidebarPrimaryForeground',
    'sidebarAccent',
    'sidebarAccentForeground',
    'sidebarBorder',
    'sidebarRing',
  ];

  /// The colour each of these takes when a theme doesn't set it (a theme from before them,
  /// or a short one). In this order, so a
  /// fallback's own fallback comes first.
  static const fallbacks = {
    'cardForeground': 'foreground',
    'popover': 'card',
    'popoverForeground': 'cardForeground',
    'accent': 'secondary',
    'accentForeground': 'secondaryForeground',
    'input': 'border',
    'ring': 'primary',
    'sidebar': 'background',
    'sidebarForeground': 'foreground',
    'sidebarPrimary': 'primary',
    'sidebarPrimaryForeground': 'primaryForeground',
    'sidebarAccent': 'accent',
    'sidebarAccentForeground': 'accentForeground',
    'sidebarBorder': 'border',
    'sidebarRing': 'ring',
  };

  /// [colors] with every missing [fallbacks] colour filled from its pair.
  static Map<String, int> withFallbacks(Map<String, int> colors) {
    final filled = {...colors};
    for (final MapEntry(:key, :value) in fallbacks.entries) {
      if (!filled.containsKey(key) && filled[value] != null) filled[key] = filled[value]!;
    }
    return filled;
  }

  /// A note's own: behind `==text==` (with its alpha) and links.
  static const note = ['highlight', 'link'];

  /// Obsidian's callout types; their aliases (`summary`, `tldr` …) take their colour.
  static const calloutTypes = [
    'note',
    'abstract',
    'info',
    'todo',
    'tip',
    'success',
    'question',
    'warning',
    'failure',
    'danger',
    'bug',
    'example',
    'quote',
  ];

  static final callouts = [for (final type in calloutTypes) 'callout.$type'];

  /// JSON Canvas' presets `"1"`…`"6"`: the colour a card shows.
  static const canvas = ['canvas.1', 'canvas.2', 'canvas.3', 'canvas.4', 'canvas.5', 'canvas.6'];

  /// A table's chart: its series, or a pie's slices, in turn.
  static const charts = ['chart.1', 'chart.2', 'chart.3', 'chart.4', 'chart.5'];

  /// The app's frame (internal 1256): tabs and the page's bar, drop targets, what dims behind
  /// dialogs and beside a drawer, the shade under sticky parts. A theme without them gets
  /// them made from its primary and background (FILE_FORMATS.md).
  static const frame = [
    'tab',
    'activeTab',
    'idleTab',
    'tabEdge',
    'dropTarget',
    'dropZone',
    'dropZoneEdge',
    'overlay',
    'scrim',
    'shade',
  ];

  /// The Terminal's sixteen colours, as programs number them (ANSI 0–15).
  static const terminalNames = [
    'black',
    'red',
    'green',
    'yellow',
    'blue',
    'magenta',
    'cyan',
    'white',
    'brightBlack',
    'brightRed',
    'brightGreen',
    'brightYellow',
    'brightBlue',
    'brightMagenta',
    'brightCyan',
    'brightWhite',
  ];

  static final terminal = [for (final name in terminalNames) 'terminal.$name'];

  /// Code's: its keywords, strings, numbers, functions and types; its comments are the muted text.
  static const code = ['code.keyword', 'code.string', 'code.number', 'code.function', 'code.type'];

  static final all = {...app, ...note, ...callouts, ...canvas, ...charts, ...frame, ...code, ...terminal};

  /// What the engine works out beside [all] and no file holds: the faint marks' colour; a tag's and
  /// the selection's ground; a hovered row, the quiet text, the cards and the fields' edge of the
  /// frame; text, quiet text and the accent on the open tab and the page's bar, and on a tab at
  /// rest; the eight [hues].
  static final worked = {
    'faint',
    'tag',
    'selection',
    'frameHover',
    'frameMuted',
    'frameCard',
    'frameField',
    'barText',
    'barMuted',
    'barAccent',
    'tabMuted',
    for (final hue in hues) 'hue.$hue',
  };

  /// The eight hues every theme has, each in its own light.
  static const hues = ['red', 'orange', 'yellow', 'green', 'teal', 'cyan', 'blue', 'purple'];

  /// Which hue each callout, canvas preset, chart colour and part of code takes (a quote's is the
  /// muted text).
  static const calloutHues = {
    'note': 'blue',
    'abstract': 'cyan',
    'info': 'blue',
    'todo': 'blue',
    'tip': 'teal',
    'success': 'green',
    'question': 'orange',
    'warning': 'orange',
    'failure': 'red',
    'danger': 'red',
    'bug': 'red',
    'example': 'purple',
  };
  static const canvasHues = ['red', 'orange', 'yellow', 'green', 'cyan', 'purple'];
  static const chartHues = ['blue', 'orange', 'green', 'purple', 'red'];
  static const codeHues = {
    'code.keyword': 'purple',
    'code.string': 'green',
    'code.number': 'orange',
    'code.function': 'blue',
    'code.type': 'teal',
  };
}
