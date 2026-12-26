import 'derive_theme.dart';
import 'theme_doc.dart';

/// A theme that comes with the app: its id as `appearance.json` names it (`builtin:<id>`), what it is
/// like in a few words, and its document: only the colours it is written as ([deriveTheme] works out
/// the rest, with its [ThemeTraits] in each mode).
typedef BuiltinTheme = ({String id, String about, ThemeDoc doc, ThemeTraits light, ThemeTraits dark});

/// The default theme's id: `default` in `appearance.json`.
const defaultBuiltinId = 'duo';

/// The built-in themes, in the order they are listed, the default first.
final List<BuiltinTheme> builtinThemes = [
  _theme(
    defaultBuiltinId,
    'Duo',
    'The default',
    light: '#FFFFFF #F1F3F7 #FFFFFF #1B1F27 #2F5FD0',
    dark: '#1C1E23 #15171B #26292F #E3E5EA #7EA2F5',
    fonts: const ThemeFonts(app: 'Inter', note: 'Inter', code: 'Geist Mono', serif: 'Source Serif 4'),
    radius: 0.8,
  ),
  _theme(
    'manuscript',
    'Manuscript',
    'Cream and dark red, serif text',
    light: '#FBF6EA #EFE6D3 #FFFCF4 #33281C #96352B',
    dark: '#231D17 #1A1511 #2F2820 #EADFCB #E08E74',
    fonts: const ThemeFonts(
      app: 'Inter',
      note: 'Source Serif 4',
      code: 'IBM Plex Mono',
      serif: 'Source Serif 4',
    ),
    radius: 0.4,
    lightTraits: const ThemeTraits(markHue: 80),
    darkTraits: const ThemeTraits(markHue: 75),
  ),
  _theme(
    'greenhouse',
    'Greenhouse',
    'White with a dark green sidebar',
    light: '#FBFCF7 #1F3A2E #FFFFFF #1E2A23 #2C7A52',
    dark: '#16231C #0E1914 #203027 #DDE7DD #8CCB93',
    lightMore: const {'sidebarForeground': 0xFFE8F0E6, 'sidebarPrimary': 0xFFA5DBA3},
    fonts: const ThemeFonts(app: 'DM Sans', note: 'DM Sans', code: 'JetBrains Mono', serif: 'Lora'),
    radius: 1.1,
    lightTraits: const ThemeTraits(markHue: 110),
    darkTraits: const ThemeTraits(markHue: 110),
  ),
  _theme(
    'fjord',
    'Fjord',
    'Blue-gray and teal',
    light: '#EFF4F7 #D3DFE7 #FAFCFD #1D2F3B #0E6E80',
    dark: '#2A3642 #212C37 #354350 #E1E9EF #82CBD6',
    fonts: const ThemeFonts(app: 'DM Sans', note: 'DM Sans', code: 'Geist Mono', serif: 'Source Serif 4'),
    radius: 0.8,
    lightTraits: const ThemeTraits(markHue: 100),
    darkTraits: const ThemeTraits(markHue: 95),
  ),
  _theme(
    'plum',
    'Plum',
    'Pink',
    light: '#FFF9F8 #F7E3E4 #FFFFFF #3A1C2A #B92D62',
    dark: '#291721 #1E1018 #38212D #F2DFE4 #F48FAE',
    fonts: const ThemeFonts(app: 'Outfit', note: 'Lora', code: 'JetBrains Mono', serif: 'Lora'),
    radius: 1.4,
    lightTraits: const ThemeTraits(markHue: 65),
    darkTraits: const ThemeTraits(markHue: 60),
  ),
  _theme(
    'typewriter',
    'Typewriter',
    'Black, white and red',
    light: '#FFFFFF #FFFFFF #FFFFFF #111111 #D3281E',
    dark: '#000000 #000000 #141414 #EDEDED #FF6A5C',
    lightMore: const {
      'border': 0xFF111111,
      'input': 0xFF111111,
      'sidebarBorder': 0xFF111111,
      'sidebarAccent': 0xFFEBEBEB,
    },
    darkMore: const {
      // Off the black page, for code and a bar's chosen step to show.
      'muted': 0xFF161616,
      'border': 0xFF4A4A4A,
      'input': 0xFF6B6B6B,
      'sidebarBorder': 0xFF4A4A4A,
      'sidebarAccent': 0xFF262626,
    },
    fonts: const ThemeFonts(
      app: 'Inter',
      note: 'IBM Plex Mono',
      code: 'IBM Plex Mono',
      serif: 'Source Serif 4',
    ),
    radius: 0,
    lightTraits: const ThemeTraits(vivid: 0.75),
    darkTraits: const ThemeTraits(vivid: 0.75),
  ),
  _theme(
    'dusk',
    'Dusk',
    'Purple, with orange in dark mode',
    light: '#F9F7FE #E6E0F6 #FFFFFF #28213F #5F45C2',
    dark: '#1E1B35 #161329 #2A2648 #E6E2F5 #F5B07A',
    fonts: const ThemeFonts(app: 'Outfit', note: 'Inter', code: 'Fira Code', serif: 'Lora'),
    radius: 1.2,
    lightTraits: const ThemeTraits(markHue: 70),
    darkTraits: const ThemeTraits(markHue: 70),
  ),
  _theme(
    'cyberpunk',
    'Cyberpunk',
    'Magenta, dark purple at night',
    light: '#FFF7FB #FBE7F2 #FFFFFF #26102C #D9106F',
    dark: '#130A20 #1B1030 #2A1B48 #F4EAFB #FF4FA0',
    lightMore: const {'border': 0xFFEFCFE0, 'highlight': 0xFFBDF3EC},
    darkMore: const {'border': 0xFF3D2A63, 'highlight': 0xFF0F5A58},
    fonts: const ThemeFonts(app: 'Outfit', note: 'Outfit', code: 'Fira Code', serif: 'Lora'),
    radius: 0.8,
    lightTraits: const ThemeTraits(vivid: 1.25),
    darkTraits: const ThemeTraits(vivid: 1.35),
  ),
];

/// The built-in theme [id], or null.
BuiltinTheme? builtinTheme(String id) => builtinThemes.where((t) => t.id == id).firstOrNull;

/// A theme from its page, frame, raised ground, text and accent in each mode, and what it says beyond
/// them.
BuiltinTheme _theme(
  String id,
  String name,
  String about, {
  required String light,
  required String dark,
  Map<String, int> lightMore = const {},
  Map<String, int> darkMore = const {},
  required ThemeFonts fonts,
  required double radius,
  ThemeTraits lightTraits = const ThemeTraits(),
  ThemeTraits darkTraits = const ThemeTraits(),
}) => (
  id: id,
  about: about,
  doc: ThemeDoc(
    name: name,
    light: {..._seeds(light), ...lightMore},
    dark: {..._seeds(dark), ...darkMore},
    radius: radius,
    fonts: fonts,
  ),
  light: lightTraits,
  dark: darkTraits,
);

Map<String, int> _seeds(String hexes) {
  final colors = [for (final h in hexes.split(' ')) 0xFF000000 | int.parse(h.substring(1), radix: 16)];
  return {
    for (final (i, key) in const ['background', 'sidebar', 'popover', 'foreground', 'primary'].indexed)
      key: colors[i],
  };
}
