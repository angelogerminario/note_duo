import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'editor_bar.dart';
import 'editor_names.dart';
import 'toolbar_menus.dart';

/// What a phone's Insert puts in, each a button with its name, on a card that looks as the toolbar over
/// it ([ToolbarPill]): in the keyboard's place, or at the bottom of the screen without one
/// (`InsertSwap`). A tile puts its thing in at the caret and gives the keyboard its place back; Date
/// opens a menu of days; Callout has a page of its own, each kind in its colour (‹ is on the toolbar).
/// More rows than there is room for scroll. It leaves in one piece, card and buttons, as the keyboard
/// comes up over it.
class InsertPanel extends StatelessWidget {
  const InsertPanel({super.key, required this.bar});

  final EditorBar bar;

  static const _column = 86.0, _widest = 760.0, _edges = 2 * ToolbarMetrics.inset;

  /// A row's height: the least it has, and the most where there is room to spread.
  static const _least = 60.0, _most = 84.0;

  /// The likeliest first.
  static const _order = [
    EditorName.photo,
    EditorName.table,
    EditorName.date,
    EditorName.link,
    EditorName.noteLink,
    EditorName.tag,
    EditorName.callout,
    EditorName.codeBlock,
    EditorName.formula,
    EditorName.diagram,
    EditorName.newCanvas,
    EditorName.divider,
    EditorName.camera,
    EditorName.inlineMath,
    EditorName.embedNote,
    EditorName.pickCanvas,
  ];

  static double _card(double width) => math.min(width - 2 * PhoneBar.margin, _widest);

  /// The most columns the card has [width] wide inside its edge.
  static int _columns(double width) => (width / _column).floor().clamp(3, 8);

  /// What it keeps free under its card.
  static double _under(BuildContext context) =>
      math.max(PhoneBar.margin, MediaQuery.viewPaddingOf(context).bottom);

  /// How high it is with all its tiles in view, on a screen [width] wide.
  static double heightFor(BuildContext context, EditorBar bar, double width) {
    final tiles = insertsOf(bar, _order).length;
    return (tiles / _columns(_card(width) - _edges)).ceil() * _least + _edges + _under(context);
  }

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: ListenableBuilder(
      listenable: Listenable.merge([bar.look, bar.swap]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final callouts = bar.swap.callouts, width = _card(box.maxWidth) - _edges;
          final room = math.max(_least, box.maxHeight - _under(context) - _edges);
          return MorphPresence(
            visible: bar.swap.open,
            child: Align(
              alignment: Alignment.topCenter,
              child: MorphItem(
                index: 0,
                scaleFrom: 0.94,
                child: ToolbarPill(
                  child: MorphSwitcher(
                    alignment: AlignmentDirectional.topStart,
                    child: MorphItem(
                      key: ValueKey(callouts),
                      index: 0,
                      scaleFrom: 0.94,
                      child: _grid(callouts ? _callouts(context) : _tiles(), width, room),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  /// [tiles] in as few columns as show every one of them in [room] (the wider a tile, the easier to
  /// hit), at least four.
  Widget _grid(List<_Tile> tiles, double width, double room) {
    final most = _columns(width);
    final needed = (tiles.length / math.max(1, (room + 0.5) ~/ _least)).ceil();
    final columns = math.min(most, math.max(4, needed)), rows = (tiles.length / columns).ceil();
    final tall = (room / math.max(1, rows)).clamp(_least, _most);
    return SizedBox(
      width: width,
      height: math.min(room, rows * tall),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (var i = 0; i < tiles.length; i += columns)
              Row(
                children: [
                  for (var j = i; j < i + columns; j++)
                    Expanded(child: j < tiles.length ? _button(tiles[j], tall) : const SizedBox()),
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<_Tile> _tiles() => [
    for (final name in insertsOf(bar, _order))
      (
        key: name.label,
        icon: Icon(name.icon),
        name: name.label,
        run: !bar.look.value.can(name)
            ? null
            : switch (name) {
                EditorName.date => (context) => unawaited(
                  bar.openMenu(context, dateMenu(bar, then: bar.swap.hide)),
                ),
                EditorName.callout => (_) => bar.swap.callouts = true,
                _ => (_) => _done(() => bar.press(name)),
              },
      ),
  ];

  List<_Tile> _callouts(BuildContext context) => [
    for (final item in bar.offered(EditorName.callout))
      (
        key: item.title,
        icon: calloutIcon(item, context.tokens.named),
        name: calloutName(item),
        run: (_) => _done(() => bar.insert(item)),
      ),
  ];

  /// Puts it in, and gives the keyboard its place back.
  void _done(VoidCallback run) {
    run();
    bar.swap.hide();
  }

  Widget _button(_Tile tile, double tall) => Builder(
    builder: (context) => ToolbarNamedButton(
      key: ValueKey('toolbar ${tile.key}'),
      icon: tile.icon,
      name: tile.name,
      label: tile.key,
      tall: tall,
      onPress: tile.run == null
          ? null
          : () {
              unawaited(context.theme.hapticFeedback.selectionClick());
              tile.run!(context);
            },
    ),
  );
}

/// A tile; nothing to run: not here.
typedef _Tile = ({String key, Widget icon, String name, void Function(BuildContext context)? run});
