import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../band_header.dart';
import '../chrome_button.dart';
import '../floating_capsule.dart';
import '../floating_nav_bar.dart';
import '../page_toolbar.dart';
import '../phone_bar.dart';
import '../phone_nav.dart';
import '../resize_thumb.dart';
import '../rule.dart';
import '../screen_header.dart';
import '../screen_page.dart';
import '../text_styles.dart';
import '../tokens.dart';
import '../tool_strip.dart';
import '../toolbar_layout.dart';
import '../toolbar_named_button.dart';
import '../toolbar_parts.dart';
import '../top_band.dart';
import 'catalog_frame.dart';
import 'catalog_part.dart';

/// What floats over a page or frames it: toolbars, the bars of screens, headers, lines.
final catalogBars = <CatalogPart>[
  CatalogPart(
    id: 'toolbar',
    title: 'Toolbar',
    shows: const {
      ToolbarPill,
      ToolbarButton,
      ToolbarDivider,
      ToolbarBackChip,
      TextFormatGlyph,
      ToolbarScroll,
      ToolbarNamedButton,
      ToolStrip,
      ToolStripButton,
    },
    builder: (_) => CatalogStates([
      const CatalogState(
        'A lit button, one that opens a page, the main action',
        ToolbarPill(
          child: ToolbarScroll(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToolbarButton(icon: Icon(FLucideIcons.bold), label: 'Bold', lit: true, onPress: catalogPress),
                ToolbarButton(icon: Icon(FLucideIcons.italic), label: 'Italic', onPress: catalogPress),
                ToolbarDivider(),
                ToolbarButton(icon: TextFormatGlyph(), label: 'Format', opens: true, onPress: catalogPress),
                ToolbarButton(
                  icon: Icon(FLucideIcons.plus),
                  label: 'Add a card',
                  text: 'Add',
                  primary: true,
                  onPress: catalogPress,
                ),
              ],
            ),
          ),
        ),
      ),
      const CatalogState('A strip across a page: a door, a lit button, one that is off', _Strip()),
      const CatalogState(
        'Buttons with their names',
        ToolbarPill(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ToolbarNamedButton(
                      icon: Icon(FLucideIcons.bold),
                      name: 'Bold',
                      lit: true,
                      onPress: catalogPress,
                    ),
                  ),
                  Flexible(
                    child: ToolbarNamedButton(
                      icon: Icon(FLucideIcons.italic),
                      name: 'Italic',
                      onPress: catalogPress,
                    ),
                  ),
                  Flexible(
                    child: ToolbarNamedButton(
                      icon: Icon(FLucideIcons.trash2),
                      name: 'Delete',
                      destructive: true,
                      onPress: catalogPress,
                    ),
                  ),
                  Flexible(
                    child: ToolbarNamedButton(icon: Icon(FLucideIcons.link), name: 'Link', onPress: null),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const CatalogState(
        'A page of it',
        ToolbarPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ToolbarBackChip(icon: TextFormatGlyph(), onPress: catalogPress),
              ToolbarButton(icon: Icon(FLucideIcons.heading1), label: 'Heading 1', onPress: catalogPress),
            ],
          ),
        ),
      ),
      const CatalogState(
        'Off',
        off: true,
        ToolbarPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ToolbarButton(icon: Icon(FLucideIcons.undo2), label: 'Undo', onPress: null),
              ToolbarButton(icon: Icon(FLucideIcons.redo2), label: 'Redo', onPress: null),
            ],
          ),
        ),
      ),
      const CatalogState(
        'Upright',
        ToolbarPill(
          axis: Axis.vertical,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ToolbarButton(icon: Icon(FLucideIcons.pen), label: 'Pen', lit: true, onPress: catalogPress),
              ToolbarDivider(),
              ToolbarButton(icon: Icon(FLucideIcons.eraser), label: 'Eraser', onPress: catalogPress),
            ],
          ),
        ),
      ),
    ]),
  ),
  CatalogPart(
    id: 'bars',
    title: 'Bars of screens',
    about: 'Slide along the first; hold the circle of the second.',
    shows: const {FloatingNavBar, PhoneNav, PhoneNavButton, PhoneBar, TabCountIcon, FloatingCapsule},
    builder: (_) => const _Bars(),
  ),
  CatalogPart(
    id: 'page-toolbar',
    title: 'A phone page’s actions',
    shows: const {PageToolbar},
    builder: (_) => const CatalogFrame(
      child: PageToolbar(
        actions: [
          (key: 'catalog-study', icon: FLucideIcons.graduationCap, label: 'Study', onPress: catalogPress),
          (key: 'catalog-add-card', icon: FLucideIcons.plus, label: 'Add Card', onPress: catalogPress),
        ],
      ),
    ),
  ),
  CatalogPart(
    id: 'screens',
    title: 'A screen’s header and edges',
    shows: const {BandHeader, ScreenPage, ScreenHeader, Rule, ResizeThumb},
    builder: (context) => CatalogColumn([
      for (final phone in const [false, true])
        CatalogState(
          phone ? 'On a phone' : 'On a computer',
          CatalogFrame(
            words: false,
            child: ScreenChrome(
              phone: phone,
              leading: const ChromeButton(
                icon: FLucideIcons.panelLeft,
                onPress: catalogPress,
                semanticsLabel: 'Sidebar',
              ),
              child: ScreenPage(
                header: const ScreenHeader(
                  title: 'To-do',
                  subtitle: '3 today',
                  actions: [HeaderButton(icon: FLucideIcons.plus, label: 'New To-do', onPress: catalogPress)],
                ),
                body: Center(child: Text('The page', style: context.text.mutedSm)),
              ),
            ),
          ),
        ),
      const CatalogState('A pushed page’s', CatalogFrame(height: 80, words: false, child: _Pushed())),
      CatalogState('Beside a camera in the corner', _BesideCamera()),
      const CatalogState('A line', Rule()),
      const CatalogStates([
        CatalogState('A column’s grip', ResizeThumb()),
        CatalogState('Held', ResizeThumb(active: true)),
      ]),
    ]),
  ),
];

/// A pushed page's header.
class _Pushed extends StatelessWidget {
  const _Pushed();

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.topCenter,
    child: BandHeader(title: 'Settings', onBack: catalogPress),
  );
}

/// The same on a folded Duo's screen: its camera in the corner, the header beside it.
class _BesideCamera extends StatelessWidget {
  @override
  Widget build(BuildContext context) => CatalogFrame(
    height: 440,
    words: false,
    child: Builder(
      builder: (context) {
        final media = MediaQuery.of(context), width = media.size.width;
        return MediaQuery(
          data: media.copyWith(padding: const EdgeInsets.only(top: 82)),
          child: TopBand(
            corner: CameraCorner.right,
            bar: Rect.fromLTRB(0, 26, width - 84, 70),
            child: Stack(
              children: [
                const _Pushed(),
                Positioned(
                  right: 29,
                  top: 29,
                  child: Container(
                    width: 37,
                    height: 37,
                    decoration: BoxDecoration(color: context.theme.colors.foreground, shape: BoxShape.circle),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Bars extends StatefulWidget {
  const _Bars();

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  var _screen = 0, _mini = false;

  FloatingNavBar _bar(String id, {bool minimizable = false}) => FloatingNavBar(
    items: [
      (key: Key('$id-notes'), icon: FLucideIcons.fileText, label: 'Notes'),
      (key: Key('$id-todo'), icon: FLucideIcons.listTodo, label: 'To-do'),
      (key: Key('$id-calendar'), icon: FLucideIcons.calendar, label: 'Calendar'),
    ],
    selected: _screen,
    onSelect: (i) => setState(() => _screen = i),
    item: FloatingNavBar.itemFor(context.tokens.scaling),
    minimizable: minimizable,
  );

  @override
  Widget build(BuildContext context) => CatalogColumn([
    CatalogStates([
      CatalogState('Whole', _bar('catalog-bar')),
      CatalogState('A circle until it is tapped', _bar('catalog-mini', minimizable: true)),
      CatalogState(
        'Its glass',
        SizedBox(
          width: 120,
          height: 48,
          child: FloatingCapsule(
            child: Center(child: Text('Floating', style: context.text.sm)),
          ),
        ),
      ),
    ]),
    CatalogState(
      'A phone’s, with the sidebar’s button',
      CatalogFrame(
        child: PhoneNav(bar: _bar('catalog-phone'), onMenu: catalogPress),
      ),
    ),
    CatalogState(
      'With the page’s own beside it',
      CatalogFrame(
        child: PhoneNav(
          bar: _bar('catalog-phone-sides'),
          start: const PhoneNavButton(icon: FLucideIcons.search, label: 'Search', onPress: catalogPress),
          end: const PhoneNavButton(
            icon: FLucideIcons.plus,
            label: 'New',
            primary: true,
            onPress: catalogPress,
          ),
        ),
      ),
    ),
    CatalogState(
      'The page’s bar (its title shrinks it)',
      CatalogFrame(
        child: PhoneBar(
          title: 'Roadmap',
          titleKey: const Key('catalog-phone-title'),
          mini: _mini,
          onExpand: () => setState(() => _mini = false),
          onTitle: (_) => setState(() => _mini = !_mini),
          leading: const [
            ChromeButton(icon: FLucideIcons.chevronLeft, onPress: catalogPress, semanticsLabel: 'Back'),
          ],
          trailing: [
            FButton.icon(
              variant: .ghost,
              style: PhoneBar.buttonStyle,
              semanticsLabel: '3 tabs',
              onPress: catalogPress,
              child: const TabCountIcon(count: 3),
            ),
          ],
        ),
      ),
    ),
  ]);
}

/// A page's strip of tools.
class _Strip extends StatelessWidget {
  const _Strip();

  static void _press(BuildContext _) {}

  @override
  Widget build(BuildContext context) => const ToolStrip(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ToolStripButton(
            icon: Icon(FLucideIcons.heading2),
            name: 'Heading 2',
            width: 132,
            door: true,
            tinted: true,
            onPress: _press,
          ),
          ToolStripButton(icon: Icon(FLucideIcons.bold), name: 'Bold', width: 80, lit: true, onPress: _press),
          ToolStripButton(
            icon: Icon(FLucideIcons.italic),
            name: 'Italic',
            width: 80,
            ringed: true,
            onPress: _press,
          ),
          ToolStripButton(
            icon: Icon(FLucideIcons.undo2),
            name: 'Undo',
            width: 44,
            bare: true,
            tip: 'Undo',
            onPress: null,
          ),
        ],
      ),
    ),
  );
}
