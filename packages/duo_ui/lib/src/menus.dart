import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'menu_entry.dart';
import 'menu_layout.dart' show MenuAlign, menuGap;
import 'menu_sheet.dart';
import 'touch.dart';

// How the app opens menus (internal DESIGN §9): one menu everywhere, phones included. It is the pen
// panel's solid pill, appearing from its button (from the touch for a context menu), forui's item
// groups inside. A barrier over the window takes the tap that closes it: nothing under it gets that
// tap (a menu's button tapped again closes it instead of opening it again). Submenus are pages in
// it. On a desktop it takes the keys: the arrows, Home, End, Return, Esc, and → and ← for submenus.
// forui's items don't close a menu: [MenuAction] does it.

/// [menu] at [context]'s widget (below it, or above when it fits better), or at [position]
/// (global) for a context menu: a point, or what it is about (the caret's line: the menu goes
/// above or below it, never over it). A button's menu is centred on it, or lined up with its edge
/// ([align]). The future completes once the menu is gone. [key] keys the menu (tests find it by that
/// key).
Future<void> showMenuOverlay({
  required BuildContext context,
  required List<FItemGroupMixin> menu,
  Rect? position,
  MenuAlign align = MenuAlign.center,
  Key? key,
}) {
  // The root layer: over the note's toolbar, a sheet or a window, never boxed in a pane's own
  // Navigator (settings', a sheet's), and with the window's keyboard (menu_entry.dart).
  final overlay = Overlay.of(context, rootOverlay: true);
  final space = overlay.context.findRenderObject()! as RenderBox;
  var anchor = Rect.zero;
  var atPoint = position != null;
  var reach = false;
  if (position != null) {
    anchor = Rect.fromPoints(
      space.globalToLocal(position.topLeft),
      space.globalToLocal(position.bottomRight),
    );
  } else {
    final box = context.findRenderObject()! as RenderBox;
    final rect = MatrixUtils.transformRect(box.getTransformTo(space), Offset.zero & box.size);
    // In an upright bar on a side: beside the bar, level with the button, 8 pt from the bar's
    // inner side (as the pen's panel is), as from a point.
    final beside = context.getElementForInheritedWidgetOfExactType<MenuBeside>();
    final barBox = beside?.findRenderObject() as RenderBox?;
    final bar = barBox == null
        ? rect
        : MatrixUtils.transformRect(barBox.getTransformTo(space), Offset.zero & barBox.size);
    // In a bar of a phone's (MenuOverBar): over the bar, its end, middle or start's.
    final over = context.getInheritedWidgetOfExactType<MenuOverBar>()?.bar.currentContext?.findRenderObject();
    final overBox = over is RenderBox && over.hasSize ? over : null;
    switch ((beside?.widget as MenuBeside?)?.side) {
      case _ when overBox != null:
        final bar = MatrixUtils.transformRect(overBox.getTransformTo(space), Offset.zero & overBox.size);
        final third = bar.width / 3;
        align = rect.center.dx > bar.right - third
            ? MenuAlign.end
            : rect.center.dx < bar.left + third
            ? MenuAlign.start
            : MenuAlign.center;
        const extra = MenuOverBar.gap - menuGap;
        anchor = Rect.fromLTRB(bar.left, bar.top - extra, bar.right, bar.bottom + extra);
        reach = true;
      case AxisDirection.right:
        (anchor, atPoint) = (Rect.fromLTWH(bar.right + menuGap, rect.top, 0, 0), true);
      case AxisDirection.left:
        (anchor, atPoint) = (Rect.fromLTWH(bar.left - menuGap, rect.top, 0, 0), true);
      case _:
        anchor = rect;
    }
  }
  final done = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => MenuEntry(
      menuKey: key,
      anchor: anchor,
      origin: space.localToGlobal(Offset.zero),
      atPoint: atPoint,
      align: align,
      reachAnchor: reach,
      menu: menu,
      onGone: () {
        if (done.isCompleted) return;
        entry
          ..remove()
          ..dispose();
        done.complete();
      },
    ),
  );
  overlay.insert(entry);
  return done.future;
}

/// Menus opened by the buttons in [child] go over [bar] (under it when there is more room there: a
/// bar at the top), [gap] points from it, as iOS's bars': lined up with its end for a button in its
/// last third (⋯), its start for one in its first, centred on it otherwise (the title's pill). A
/// menu that took its button's middle, clamped to the screen, stood off the bar's end, over its
/// edge. It reaches as far across as the bar does, over the folded Duo's strip with it.
class MenuOverBar extends InheritedWidget {
  const MenuOverBar({super.key, required this.bar, required super.child});

  /// The bar's box.
  final GlobalKey bar;

  /// The space between the bar and its menus.
  static const gap = 10.0;

  @override
  bool updateShouldNotify(MenuOverBar oldWidget) => bar != oldWidget.bar;
}

/// Menus opened by the buttons in [child] go beside them, toward [side] (left or right): an
/// upright toolbar on a side of the window opens them inward. Up and down: as anywhere.
class MenuBeside extends InheritedWidget {
  const MenuBeside({super.key, required this.side, required super.child});

  final AxisDirection side;

  @override
  bool updateShouldNotify(MenuBeside oldWidget) => side != oldWidget.side;
}

/// [menu] as a context menu at [position] (global); with a [subject], on a phone, as a sheet
/// ([showMenuSheet]).
Future<void> showContextMenu(
  BuildContext context,
  Offset position,
  List<FItemGroupMixin> menu, {
  MenuSubject? subject,
}) => subject != null && menusAreSheets(context)
    ? showMenuSheet(context, subject, menu)
    : showMenuOverlay(context: context, menu: menu, position: position & Size.zero);

/// [menu] as a context menu about [area] (global: the caret's line), above or below it.
Future<void> showContextMenuBy(BuildContext context, Rect area, List<FItemGroupMixin> menu) =>
    showMenuOverlay(context: context, menu: menu, position: area);

/// [menu] as a context menu on a right click (or a trackpad's secondary click) and, on a touch
/// device when [longPress], a long press. Not forui's `FContextMenu`: it opens the app's menu,
/// and a long press can be turned off where it drags.
class AppContextMenu extends StatelessWidget {
  const AppContextMenu({
    super.key,
    this.menu = const [],
    this.menuOf,
    required this.child,
    this.longPress = true,
    this.subject,
  });

  final List<FItemGroupMixin> menu;

  /// Makes the menu as it is opened, instead of [menu]: for a list's rows, which would each make
  /// theirs as they are built.
  final List<FItemGroupMixin> Function()? menuOf;
  final Widget child;

  /// Whether a long press opens the menu on a touch device (off where a long press drags).
  final bool longPress;

  /// Whose menu it is: on a phone the menu is a sheet with this at its top.
  final MenuSubject? subject;

  @override
  Widget build(BuildContext context) => menu.isEmpty && menuOf == null
      ? child
      : GestureDetector(
          behavior: HitTestBehavior.translucent,
          // Not a stop of its own for a screen reader (a secondary tap reads as a tap, on a node
          // without a name): the child is. A double tap held there reaches this as a long press.
          excludeFromSemantics: true,
          onLongPressStart: context.isTouch && longPress ? (d) => _show(context, d.globalPosition) : null,
          onSecondaryTapDown: (d) => _show(context, d.globalPosition),
          child: child,
        );

  Future<void> _show(BuildContext context, Offset at) =>
      showContextMenu(context, at, menuOf?.call() ?? menu, subject: subject);
}

/// One action in a menu: forui's `FItem`, which closes the menu it is in, then runs
/// [onPress]. Without [onPress] it shows greyed (a note such as "No Files"). [checked] marks
/// the current choice of a group (a check at the end). [leading] in place of [icon] draws
/// something else there (a colour's dot).
class MenuAction extends StatelessWidget with FItemMixin {
  const MenuAction({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.onPress,
    this.destructive = false,
    this.checked = false,
    this.shortcut,
    this.subtitle,
    this.titleStyle,
  });

  final String title;

  /// A second line under [title] (the phone menu's "Edited 2 min ago").
  final String? subtitle;

  /// How [title] is written, over the menu's own style (a heading in its size).
  final TextStyle? titleStyle;
  final IconData? icon;
  final Widget? leading;
  final VoidCallback? onPress;
  final bool destructive, checked;

  /// The keys that do the same, shown at the end (`⌘N`).
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    final onPress = this.onPress;
    return FItem(
      variant: destructive ? .destructive : .primary,
      enabled: onPress != null,
      prefix: leading ?? (icon == null ? null : Icon(icon)),
      title: Text(title, style: titleStyle),
      subtitle: subtitle == null ? null : Text(subtitle!),
      details: shortcut == null ? null : Text(shortcut!),
      suffix: checked ? const Icon(FLucideIcons.check) : null,
      onPress: onPress == null
          ? null
          : () {
              MenuScope.close(context);
              onPress();
            },
    );
  }
}

/// A submenu: an item that shows [submenu] in the menu in place of its page, under a row back
/// to it (→ opens it too, ← and Esc go back).
class MenuSubmenu extends StatelessWidget with FItemMixin {
  const MenuSubmenu({super.key, required this.title, this.icon, this.leading, required this.submenu});

  final String title;
  final IconData? icon;

  /// In [icon]'s place (an icon set in under the row over it).
  final Widget? leading;
  final List<FItemGroupMixin> submenu;

  @override
  Widget build(BuildContext context) {
    final open = MenuScope.of(context)?.onSubmenu;
    return Shortcuts(
      shortcuts: const {SingleActivator(LogicalKeyboardKey.arrowRight): ActivateIntent()},
      child: FItem(
        prefix: leading ?? (icon == null ? null : Icon(icon)),
        title: Text(title),
        suffix: const Icon(FLucideIcons.chevronRight),
        onPress: open == null ? null : () => open(title, submenu),
      ),
    );
  }
}
