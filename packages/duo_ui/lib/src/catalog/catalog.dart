import 'catalog_bars.dart';
import 'catalog_buttons.dart';
import 'catalog_feedback.dart';
import 'catalog_fields.dart';
import 'catalog_motion.dart';
import 'catalog_overlays.dart';
import 'catalog_part.dart';
import 'catalog_rows.dart';
import 'catalog_theme.dart';

/// Every component of the library, in groups: a new one gets its place here, or a line in
/// [catalogLeftOut] (`test/catalog_test.dart` checks it).
final catalog = <(String, List<CatalogPart>)>[
  ('Theme', catalogTheme),
  ('Buttons', catalogButtons),
  ('Fields', catalogFields),
  ('Rows', catalogRows),
  ('Overlays', catalogOverlays),
  ('Feedback', catalogFeedback),
  ('Bars', catalogBars),
  ('Motion', catalogMotion),
];

/// The widgets with nothing of their own to see, and what they do.
const catalogLeftOut = <String, String>{
  'ActiveSide': 'says which of two pages side by side is in use',
  'BackSwipeArea': 'swipes a page back from anywhere on it',
  'CaptionRoom': 'the room the window’s buttons take',
  'CommandBox': 'the command dialog’s frame',
  'CommandFilterRow': 'the command dialog’s chips, once something is typed',
  'PageSearch': 'a phone’s Home has it around its search field',
  'CommandRows': 'a group of the command dialog’s rows',
  'CommandSearch': 'what the command dialog has in it',
  'FloatingBarsScope': 'holds the bars menus keep clear of',
  'KeptScroll': 'keeps a list’s place',
  'MenuBeside': 'where a bar’s menus open',
  'MenuEntry': 'a menu’s place in the overlay (showMenuOverlay shows it)',
  'MenuOverBar': 'where a bar’s menus open',
  'MenuScope': 'how a menu’s items close it',
  'MenuScroll': 'a long menu’s scrolling',
  'MorphLook': 'how a morph paints (MorphItem, MorphEntrance)',
  'PageColumn': 'a page’s width',
  'PanelHost': 'a panel’s page in a screen’s own frame',
  'PanelScope': 'holds a panel’s title',
  'ScreenChrome': 'what the app puts in a screen’s header',
  'SheetLayer': 'where sheets open',
  'SizeScale': 'the Size option’s scale',
  'SurfaceTheme': 'the text of a ground that isn’t the page’s',
  'ThemeLook': 'the theme beside forui’s',
  'ToolbarArea': 'where the editor’s toolbar floats',
  'ToolbarAxis': 'which way a toolbar runs',
  'TopBand': 'the height of a phone’s top bar',
  'TopBandBox': 'the top bar’s room in a drawer',
  'WindowCaptionScope': 'the window’s title bar',
  'WholeRow': 'a row of a list WholeRows ends',
  'WholeRows': 'ends the command dialog’s list on a whole row',
};
