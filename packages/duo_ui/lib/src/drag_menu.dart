import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FBuildContext, FItemGroupMixin;

import 'menu_sheet.dart';
import 'menus.dart';
import 'touch.dart';

/// A row that drags and has a menu (a file in the sidebar, a to-do onto a day): a mouse drags at
/// once (a right click: the menu); a touch holds first, and a hold that doesn't move shows the menu
/// when the finger lifts.
class DragWithMenu<T extends Object> extends StatefulWidget {
  const DragWithMenu({
    super.key,
    required this.data,
    required this.feedback,
    this.menu = const [],
    this.menuOf,
    required this.child,
    this.anchor = pointerDragAnchorStrategy,
    this.subject,
  });

  final T data;

  /// What follows the pointer.
  final Widget feedback;
  final List<FItemGroupMixin> menu;

  /// Makes the menu as it is opened, instead of [menu] ([AppContextMenu.menuOf]).
  final List<FItemGroupMixin> Function()? menuOf;
  final Widget child;
  final DragAnchorStrategy anchor;

  /// Whose menu it is: on a phone the menu is a sheet with this at its top, the row lit meanwhile.
  final MenuSubject? subject;

  @override
  State<DragWithMenu<T>> createState() => _DragWithMenuState<T>();
}

class _DragWithMenuState<T extends Object> extends State<DragWithMenu<T>> {
  /// Where the last touch went down: a hold that doesn't move shows the menu there.
  Offset _pointer = Offset.zero;
  double _travel = 0;

  /// Its menu's sheet is open.
  bool _held = false;

  Future<void> _showMenu() async {
    final w = widget;
    if (w.subject != null && menusAreSheets(context)) setState(() => _held = true);
    await showContextMenu(context, _pointer, w.menuOf?.call() ?? w.menu, subject: w.subject);
    if (mounted && _held) setState(() => _held = false);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, dimmed = Opacity(opacity: 0.5, child: w.child);
    if (!context.isTouch) {
      return AppContextMenu(
        menu: w.menu,
        menuOf: w.menuOf,
        subject: w.subject,
        child: Draggable<T>(
          data: w.data,
          feedback: w.feedback,
          dragAnchorStrategy: w.anchor,
          childWhenDragging: dimmed,
          child: w.child,
        ),
      );
    }
    return AppContextMenu(
      menu: w.menu,
      menuOf: w.menuOf,
      subject: w.subject,
      longPress: false,
      child: Listener(
        onPointerDown: (e) => _pointer = e.position,
        child: LongPressDraggable<T>(
          data: w.data,
          feedback: w.feedback,
          dragAnchorStrategy: w.anchor,
          childWhenDragging: dimmed,
          hapticFeedbackOnStart: true,
          onDragStarted: () => _travel = 0,
          onDragUpdate: (d) => _travel += d.delta.distance,
          onDraggableCanceled: (_, _) {
            if (mounted && _travel < 8 && (w.menuOf != null || w.menu.isNotEmpty)) unawaited(_showMenu());
          },
          child: _HeldRow(held: _held, child: w.child),
        ),
      ),
    );
  }
}

/// [child], lit while its menu's sheet is open ([held]): which row the sheet is about. The sheet
/// dims the rest.
class _HeldRow extends StatelessWidget {
  const _HeldRow({required this.held, required this.child});

  final bool held;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = context.theme.colors.primary;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        color: held ? color.withValues(alpha: 0.12) : null,
        border: held ? Border.all(color: color, width: 2) : null,
        borderRadius: context.theme.style.borderRadius.md,
      ),
      child: child,
    );
  }
}
