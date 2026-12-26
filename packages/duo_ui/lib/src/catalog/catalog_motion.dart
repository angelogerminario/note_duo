import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../appear.dart';
import '../light_morph.dart';
import '../look_fade.dart';
import '../morph.dart';
import '../motion.dart';
import '../page_push.dart';
import '../reflow_grid.dart';
import '../screen_stack.dart';
import '../text_styles.dart';
import '../tokens.dart';
import '../toolbar_parts.dart';
import 'catalog_frame.dart';
import 'catalog_part.dart';

/// How things come, go and change: each with the button that plays it. With Reduce Motion they
/// just change.
final catalogMotion = <CatalogPart>[
  CatalogPart(
    id: 'morph',
    title: 'Morph',
    about: 'Blurs out and in, the box springing to its new size. Toolbars and the files list.',
    shows: const {MorphSwitcher, MorphItem, MorphPresence, MorphEntrance, LightMorph},
    builder: (_) => const _Morphs(),
  ),
  CatalogPart(
    id: 'pages',
    title: 'Pages and screens',
    shows: const {LookFade, PagePush, ScreenStack, PageGlide, ReflowGrid, Appear, FadeNew, LightMorphPages},
    builder: (_) => const _Pages(),
  ),
];

/// A sample and the button that plays it.
class _Played extends StatelessWidget {
  const _Played({required this.name, required this.id, required this.onPlay, required this.child});

  final String name, id;
  final VoidCallback onPlay;
  final Widget child;

  @override
  Widget build(BuildContext context) => CatalogState(
    name,
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.tokens.gap,
      children: [
        child,
        FButton(
          key: Key('play-$id'),
          variant: .outline,
          size: .sm,
          mainAxisSize: .min,
          semanticsLabel: 'Play $name',
          onPress: onPlay,
          child: const Text('Play'),
        ),
      ],
    ),
  );
}

class _Morphs extends StatefulWidget {
  const _Morphs();

  @override
  State<_Morphs> createState() => _MorphsState();
}

class _MorphsState extends State<_Morphs> with SingleTickerProviderStateMixin {
  var _bar = 0, _shown = true, _row = true, _menu = true;
  late final _entrance = AnimationController(vsync: this, duration: Motion.toolbar, value: 1);

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  void _playRow() {
    setState(() => _row = !_row);
    _entrance.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    const bars = [
      [FLucideIcons.bold, FLucideIcons.italic, FLucideIcons.strikethrough],
      [FLucideIcons.heading1, FLucideIcons.heading2],
    ];
    const names = ['Bold', 'Italic', 'Strikethrough'], headings = ['Heading 1', 'Heading 2'];
    return CatalogStates([
      _Played(
        name: 'A toolbar’s pages',
        id: 'switcher',
        onPlay: () => setState(() => _bar = 1 - _bar),
        child: ToolbarPill(
          child: MorphSwitcher(
            child: Row(
              key: ValueKey(_bar),
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, icon) in bars[_bar].indexed)
                  MorphItem(
                    index: i,
                    child: ToolbarButton(
                      icon: Icon(icon),
                      label: (_bar == 0 ? names : headings)[i],
                      onPress: catalogPress,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      _Played(
        name: 'Comes and goes',
        id: 'presence',
        onPlay: () => setState(() => _shown = !_shown),
        child: SizedBox(
          height: ToolbarMetrics.height,
          width: 120,
          child: MorphPresence(
            visible: _shown,
            child: const MorphItem(
              index: 0,
              child: ToolbarPill(
                child: ToolbarButton(icon: Icon(FLucideIcons.pen), label: 'Pen', onPress: catalogPress),
              ),
            ),
          ),
        ),
      ),
      _Played(
        name: 'A menu, without the blur',
        id: 'light',
        onPlay: () => setState(() => _menu = !_menu),
        child: SizedBox(
          height: ToolbarMetrics.height,
          width: 120,
          child: LightMorph(
            visible: _menu,
            alignment: Alignment.topCenter,
            child: const ToolbarPill(child: Center(child: Text('Menu'))),
          ),
        ),
      ),
      _Played(
        name: 'A list’s row',
        id: 'entrance',
        onPlay: _playRow,
        child: MorphEntrance(
          animation: _entrance,
          leaving: !_row,
          child: FBadge(child: const Text('Roadmap')),
        ),
      ),
    ]);
  }
}

class _Pages extends StatefulWidget {
  const _Pages();

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  var _words = 0;
  var _pushed = false, _screen = 'Notes', _grid = false, _step = 0, _shown = true, _primary = true;
  bool _glided = false;

  Widget _page(BuildContext context, String name) => ColoredBox(
    color: context.theme.colors.background,
    child: Center(child: Text(name, style: context.text.sm)),
  );

  @override
  Widget build(BuildContext context) => CatalogStates([
    _Played(
      name: 'Comes and goes',
      id: 'appear',
      onPlay: () => setState(() => _shown = !_shown),
      child: SizedBox(
        height: 40,
        child: Appear(
          visible: _shown,
          child: FBadge(child: const Text('Saved')),
        ),
      ),
    ),
    _Played(
      name: 'A panel’s pages',
      id: 'pages',
      onPlay: () => setState(() => _step = 1 - _step),
      child: SizedBox(
        width: 240,
        child: FCard(
          child: Padding(
            padding: EdgeInsets.all(context.tokens.gap),
            child: LightMorphPages(
              child: Text(
                key: ValueKey(_step),
                _step == 0
                    ? 'A short page.'
                    : 'A longer page: the panel grows to its height, the words wrap.',
              ),
            ),
          ),
        ),
      ),
    ),
    _Played(
      name: 'New words',
      id: 'new',
      onPlay: () => setState(() => _words = 1 - _words),
      child: FadeNew(child: Text(key: ValueKey(_words), _words == 0 ? 'Not saved' : 'Saved')),
    ),
    _Played(
      name: 'A new look',
      id: 'look',
      onPlay: () => setState(() => _primary = !_primary),
      child: LookFade(
        look: _primary,
        child: FBadge(variant: _primary ? .primary : .outline, child: const Text('Theme')),
      ),
    ),
    _Played(
      name: 'Opened and gone back from',
      id: 'push',
      onPlay: () => setState(() => _pushed = !_pushed),
      child: SizedBox(
        width: 240,
        child: CatalogFrame(
          height: 100,
          words: false,
          child: PagePush(
            id: _pushed,
            move: _pushed ? PageMove.push : PageMove.pop,
            color: context.theme.colors.background,
            child: _page(context, _pushed ? 'The note' : 'Home'),
          ),
        ),
      ),
    ),
    _Played(
      name: 'Screens swapped',
      id: 'screens',
      onPlay: () => setState(() => _screen = _screen == 'Notes' ? 'To-do' : 'Notes'),
      child: SizedBox(
        width: 240,
        child: CatalogFrame(
          height: 100,
          words: false,
          child: ScreenStack<String>(current: _screen, builder: _page),
        ),
      ),
    ),
    _Played(
      name: 'Page opened beside the sidebar',
      id: 'glide',
      onPlay: () => setState(() => _glided = !_glided),
      child: SizedBox(
        width: 240,
        child: CatalogFrame(
          height: 100,
          words: false,
          child: PageGlide(
            id: _glided,
            side: _glided ? 1 : -1,
            child: _page(context, _glided ? 'The note' : 'Home'),
          ),
        ),
      ),
    ),
    _Played(
      name: 'Cards in columns',
      id: 'reflow',
      onPlay: () => setState(() => _grid = !_grid),
      child: SizedBox(
        width: 260,
        child: ReflowGrid(
          mode: _grid ? ReflowMode.grid : ReflowMode.masonry,
          minColumnWidth: 70,
          gap: context.tokens.gap,
          children: [
            for (final (i, lines) in const [2, 1, 3, 1, 2].indexed)
              FCard(
                key: ValueKey(i),
                child: Padding(
                  padding: EdgeInsets.all(context.tokens.gap / 2),
                  child: Text(List.filled(lines, 'Line').join('\n'), style: context.text.xs2),
                ),
              ),
          ],
        ),
      ),
    ),
  ]);
}
