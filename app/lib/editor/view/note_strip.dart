import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../editor_scope.dart';
import 'editor_bar.dart';
import 'editor_names.dart';
import 'strip_walk.dart';
import 'toolbar_look.dart';
import 'toolbar_menus.dart';

/// The editing toolbar of a wide window: a quiet strip across the note's pane, under the page's bar,
/// or across the top of a canvas's board while a card is typed in. Its buttons stay the same and where
/// they are:
///
///   Heading ⌄ · List ⌄ │ Bold · Italic · Link · Style ⌄ │ Insert ⌄            Undo (Redo) (✕)
///
/// Heading and List say what the caret is in, their widths fixed. A door opens a menu under it. In a
/// narrower pane Bold, Italic and Link are only in Style; narrower still, the doors are their icons. The
/// buttons glide to their new widths as the pane is resized.
/// ✕ puts a touch screen's keyboard away. It never takes the focus.
class NoteStrip extends StatelessWidget {
  const NoteStrip({super.key, required this.bar, this.top = 0});

  final EditorBar bar;

  /// The safe area over it, on its ground.
  final double top;

  /// Whether the window is wide enough for it; a narrower one has a phone's, on the keyboard.
  static bool fits(BuildContext context) => !ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);

  static const height = ToolStrip.height;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    child: AppContextMenu(
      longPress: false,
      menuOf: () => [
        FItemGroup(
          children: [
            MenuAction(
              title: 'Hide Toolbar',
              icon: FLucideIcons.eyeOff,
              onPress: EditorScope.hideToolbar(context),
            ),
          ],
        ),
      ],
      child: ToolStrip(
        padding: EdgeInsets.only(top: top),
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, box) => ValueListenableBuilder(
              valueListenable: bar.look,
              builder: (context, look, _) => _Buttons(bar: bar, look: look, room: box.maxWidth),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Buttons extends StatelessWidget {
  const _Buttons({required this.bar, required this.look, required this.room});

  final EditorBar bar;
  final ToolbarLook look;
  final double room;

  // The buttons' widths, for the longest thing each says ("Heading 2", "Numbers").
  static const _heading = 128.0, _list = 118.0, _style = 100.0, _insert = 100.0, _word = 78.0;

  @override
  Widget build(BuildContext context) {
    final touch = context.isTouch, scale = MediaQuery.textScalerOf(context).scale(1) * context.tokens.scaling;
    final icon = touch ? 44.0 : 36.0, sides = context.tokens.gap / 2;
    final ends = icon * (touch ? 3 : 2) + 2 * sides;
    double wide(double width) => width * math.max(1, scale);
    const lines = 2 * ToolbarDivider.width;
    final doors = wide(_heading + _list + _style + _insert);
    final words = doors + lines + ends <= room; // else their icons alone
    final all = doors + wide(3 * _word) + lines + ends <= room;
    final divided = words || 4 * _bare + lines + ends <= room;
    final bare = math.min(_bare, (room - ends - (divided ? lines : 0)) / 4);

    Widget stop(
      String key,
      void Function(BuildContext context)? press,
      Widget Function({required bool ringed}) make,
    ) => WalkStop(
      key: ValueKey('walk $key'),
      walk: bar.walk,
      onPress: press,
      builder: (context, {required ringed}) => make(ringed: ringed),
    );

    Widget door(
      String key,
      EditorName? now,
      Widget icon,
      double width,
      bool can,
      List<FItemGroupMixin> Function() menu,
    ) {
      final name = now?.label ?? key;
      final press = can
          ? (BuildContext context) => unawaited(bar.openMenu(context, menu(), align: MenuAlign.start))
          : null;
      return stop(
        key,
        press,
        ({required ringed}) => _Glide(
          width: words ? wide(width) : bare,
          builder: (context, at) {
            // Its words only where they fit whole.
            final named = words && at >= wide(width) - 0.5;
            return ToolStripButton(
              key: ValueKey('toolbar $key'),
              ringed: ringed,
              icon: now == null ? icon : Icon(now.icon),
              name: name,
              width: at,
              bare: !named,
              door: true,
              tinted: now != null,
              tip: words ? null : name,
              onPress: press,
            );
          },
        ),
      );
    }

    Widget button(EditorName name, double width, {bool bare = false}) {
      final press = look.can(name) ? (BuildContext _) => bar.press(name) : null;
      return stop(
        name.label,
        press,
        ({required ringed}) => ToolStripButton(
          key: ValueKey('toolbar ${name.label}'),
          ringed: ringed,
          icon: Icon(name.icon),
          name: name.label,
          width: width,
          bare: bare,
          lit: look.lit(name),
          tip: tipOf(name, named: !bare),
          onPress: press,
        ),
      );
    }

    /// A button that is only there with room for [all], its place opening and closing.
    Widget word(EditorName name) {
      final whole = wide(_word);
      return _Glide(
        width: all ? whole : 0,
        builder: (context, at) => at <= 0
            ? const SizedBox.shrink()
            : SizedBox(
                width: at,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: AlignmentDirectional.centerStart,
                    minWidth: whole,
                    maxWidth: whole,
                    child: Opacity(opacity: (at / whole).clamp(0, 1), child: button(name, whole)),
                  ),
                ),
              ),
      );
    }

    final line = divided ? const ToolbarDivider() : const SizedBox.shrink();
    final doorsAndWords = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        door(
          'Heading',
          look.heading,
          const Icon(FLucideIcons.heading),
          _heading,
          look.takesBlocks,
          () => headingMenu(context, bar),
        ),
        door('List', look.list, const Icon(FLucideIcons.list), _list, look.takesBlocks, () => listMenu(bar)),
        line,
        for (final name in const [EditorName.bold, EditorName.italic, EditorName.link]) word(name),
        door('Style', null, const TextFormatGlyph(), _style, !look.formats.verbatim, () => styleMenu(bar)),
        line,
        door(
          'Insert',
          null,
          const Icon(AppIcons.add),
          _insert,
          !look.formats.verbatim,
          () => insertMenu(context, bar),
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: sides),
      child: Row(
        children: [
          // Gliding, they may be wider than their room for a moment.
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: AlignmentDirectional.centerStart,
                minWidth: 0,
                maxWidth: double.infinity,
                child: doorsAndWords,
              ),
            ),
          ),
          // Redo has its place kept: Undo stays under the pointer that pressed it.
          button(EditorName.undo, icon, bare: true),
          look.canRedo ? button(EditorName.redo, icon, bare: true) : SizedBox(width: icon),
          if (touch)
            ToolStripButton(
              key: const ValueKey('toolbar Hide keyboard'),
              icon: const Icon(AppIcons.close),
              name: 'Hide keyboard',
              width: icon,
              bare: true,
              tip: 'Hide keyboard',
              onPress: look.focused ? (_) => bar.hideKeyboard() : null,
            ),
        ],
      ),
    );
  }

  static const _bare = 48.0;
}

/// What [builder] makes of a width on its way to [width], at once the first time.
class _Glide extends StatelessWidget {
  const _Glide({required this.width, required this.builder});

  final double width;
  final Widget Function(BuildContext context, double at) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: width),
    duration: context.motion(Motion.light),
    curve: Motion.ease,
    builder: (context, at, _) => builder(context, at),
  );
}

/// What a pointer over [name]'s button shows: its keys, its name too where it isn't written.
String? tipOf(EditorName name, {required bool named}) => switch (keysOf(name)) {
  final keys? => '${name.label} $keys',
  null => named ? null : name.label,
};
