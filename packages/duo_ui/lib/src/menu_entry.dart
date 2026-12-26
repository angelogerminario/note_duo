import 'dart:math' as math;

import 'package:flutter/rendering.dart' show SemanticsRole;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:theme_files/theme_files.dart' show ShadowSize;

import 'floating_bars.dart';
import 'light_morph.dart';
import 'menu_layout.dart';
import 'menu_scroll.dart';
import 'menu_style.dart';
import 'tokens.dart';
import 'toolbar_parts.dart' show ToolbarPill, ToolbarMetrics;
import 'touch.dart';

// The app's menu itself (menus.dart opens it).

/// How a `MenuAction` closes the menu it is in, and a `MenuSubmenu` opens its page in it.
class MenuScope extends InheritedWidget {
  const MenuScope({super.key, required this.onClose, this.onSubmenu, required super.child});

  final VoidCallback onClose;
  final void Function(String title, List<FItemGroupMixin> submenu)? onSubmenu;

  static MenuScope? of(BuildContext context) => context.getInheritedWidgetOfExactType<MenuScope>();

  static void close(BuildContext context) => of(context)?.onClose();

  @override
  bool updateShouldNotify(MenuScope oldWidget) => false;
}

/// A menu in the overlay (`showMenuOverlay`'s): the barrier, then the menu on its side of [anchor].
/// Its first frame lays the menu out unseen to measure its whole height (the side it takes depends
/// on it); it appears from the next one. Its room is the window's safe part above the keyboard and
/// the [FloatingBars] (the note's toolbar on it): it takes its side again whenever that changes
/// (the keyboard comes up).
class MenuEntry extends StatefulWidget {
  const MenuEntry({
    super.key,
    required this.menuKey,
    required this.anchor,
    this.origin = Offset.zero,
    required this.atPoint,
    this.align = MenuAlign.center,
    this.reachAnchor = false,
    required this.menu,
    required this.onGone,
  });

  final Key? menuKey;
  final Rect anchor;

  /// Where the overlay's top left is in the window (the bars' boxes are the window's).
  final Offset origin;
  final bool atPoint;

  /// How a button's menu lines up with [anchor] across.
  final MenuAlign align;

  /// Whether the menu may go as far across as [anchor] does, past the window's safe part (a
  /// phone's bar over the folded Duo's strip: `MenuOverBar`).
  final bool reachAnchor;
  final List<FItemGroupMixin> menu;
  final VoidCallback onGone;

  @override
  State<MenuEntry> createState() => MenuEntryState();
}

/// A menu's space from the window's edges (inside its safe area and above the keyboard).
const _margin = 12.0;

/// The room a menu is measured in: more than any window, so it lays out all its items.
const _measureRoom = 100000.0;

class MenuEntryState extends State<MenuEntry> {
  final _measured = GlobalKey();
  Size? _natural; // the first page's size with all its items, once measured
  Rect? _bounds;
  var _open = false;
  FloatingBars? _bars;

  /// The submenus open, deepest last; [_page] numbers each page shown (its key).
  final _pages = <({String title, List<FItemGroupMixin> groups})>[];
  var _page = 0;

  late final _scope = FocusScopeNode(debugLabel: 'menu', traversalEdgeBehavior: .closedLoop);

  /// What had the focus before the menu took it (a desktop's), given back as it closes.
  FocusNode? _before;

  /// Whether the keys move in it (a new page then focuses its first item).
  var _keys = false;

  /// Whether the menu is touched here (a phone, an iPad: [TouchContext.isTouch]): it leaves the
  /// focus where it is (the keyboard stays with its field); on a desktop it takes it, for its
  /// keys.
  var _touch = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _placeIt());
    FocusManager.instance.addEarlyKeyEventHandler(_escape);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _touch = context.isTouch;
    final bars = FloatingBars.of(context);
    if (bars == _bars) return;
    _bars?.removeListener(_barsMoved);
    _bars = bars?..addListener(_barsMoved);
  }

  void _barsMoved() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _bars?.removeListener(_barsMoved);
    FocusManager.instance.removeEarlyKeyEventHandler(_escape);
    _scope.dispose();
    super.dispose();
  }

  /// Esc from a keyboard on a phone or an iPad, where the menu leaves the focus with the field
  /// it was opened from: it goes back from a submenu or closes the menu (as it closed the sheet
  /// menus were there before). It hears the key before what has the focus, and keeps it: the window
  /// or the field under the menu (Settings closes on Esc) doesn't get it too.
  KeyEventResult _escape(KeyEvent event) {
    if (!_touch || event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape || !_open) {
      return KeyEventResult.ignored;
    }
    _pages.isEmpty ? _close() : _pop();
    return KeyEventResult.handled;
  }

  void _placeIt() {
    final box = _measured.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || _bounds == null) return;
    final size = box != null && box.hasSize ? box.size : Size.zero;
    setState(() {
      _natural = size;
      _open = true;
    });
    if (_touch) return; // a phone's keyboard stays with its field
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open) return;
      _before = FocusManager.instance.primaryFocus;
      _scope.requestFocus();
    });
  }

  void _close() {
    if (!_open) return;
    if (_scope.hasFocus) {
      final before = _before;
      before != null && (before.context?.mounted ?? false) ? before.requestFocus() : _scope.unfocus();
    }
    setState(() => _open = false);
  }

  /// Gone: out of the overlay (after the frame when it went inside one: at once).
  void _gone() {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => widget.onGone());
    } else {
      widget.onGone();
    }
  }

  void _push(String title, List<FItemGroupMixin> groups) {
    setState(() {
      _pages.add((title: title, groups: groups));
      _page++;
    });
    _focusFirst();
  }

  void _pop() {
    if (_pages.isEmpty) return;
    setState(() {
      _pages.removeLast();
      _page++;
    });
    _focusFirst();
  }

  /// The items that take the focus, in reading order.
  List<FocusNode> _items() => ReadingOrderTraversalPolicy()
      .sortDescendants(
        _scope.traversalDescendants.where((n) => n is! FocusScopeNode && n.enclosingScope == _scope),
        _scope,
      )
      .toList();

  void _focusFirst() {
    if (!_keys) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final items = _items();
      // A submenu's first item, after the row back.
      if (items.isNotEmpty) items[math.min(_pages.isEmpty ? 0 : 1, items.length - 1)].requestFocus();
    });
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || !_open) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _pages.isEmpty ? _close() : _pop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft && _pages.isNotEmpty) {
      _keys = true;
      _pop();
      return KeyEventResult.handled;
    }
    final items = _items();
    if (items.isEmpty) return KeyEventResult.ignored;
    final current = items.indexWhere((n) => n.hasPrimaryFocus);
    final int index;
    if (key == LogicalKeyboardKey.arrowDown) {
      index = (current + 1) % items.length;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      index = (math.max(current, 0) - 1) % items.length;
    } else if (key == LogicalKeyboardKey.home) {
      index = 0;
    } else if (key == LogicalKeyboardKey.end) {
      index = items.length - 1;
    } else {
      return KeyEventResult.ignored;
    }
    _keys = true;
    final item = items[index]..requestFocus();
    // Scrolled into view, clear of the arrows (a menu taller than its room).
    if (item.context case final c?) MenuScroll.maybeOf(c)?.reveal(c);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, window) {
      final media = MediaQuery.of(context);
      // Above the keyboard and the bars on it (not one the menu was opened from).
      var floor = window.maxHeight - math.max(media.padding.bottom, media.viewInsets.bottom);
      final bar = _bars?.floorFor(widget.anchor.shift(widget.origin));
      if (bar != null && bar - widget.origin.dy < floor) floor = bar - widget.origin.dy;
      final anchor = widget.anchor;
      final reach = widget.reachAnchor;
      final bounds = _bounds = Rect.fromLTRB(
        reach ? math.min(media.padding.left + _margin, anchor.left) : media.padding.left + _margin,
        media.padding.top + _margin,
        reach
            ? math.max(window.maxWidth - media.padding.right - _margin, anchor.right)
            : window.maxWidth - media.padding.right - _margin,
        math.max(media.padding.top + _margin, floor - _margin),
      );
      final rooms = menuRooms(widget.anchor, bounds);
      final natural = _natural;
      final place = natural == null
          ? null
          : placeMenu(widget.anchor, natural, bounds, atPoint: widget.atPoint, align: widget.align);
      final room = math.max(
        menuMinRoom,
        place == null ? math.max(rooms.above, rooms.below) : (place.above ? rooms.above : rooms.below),
      );
      return BlockSemantics(
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_open,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => _close(),
                  onPointerPanZoomStart: (_) => _close(),
                ),
              ),
            ),
            if (place == null)
              Positioned(
                left: 0,
                top: 0,
                child: Offstage(
                  // Its whole height (as much as a menu could ever be).
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: math.max(0, bounds.width)),
                    child: KeyedSubtree(key: _measured, child: _menu(context, _measureRoom, live: false)),
                  ),
                ),
              ),
            CustomSingleChildLayout(
              delegate: MenuLayout(
                anchor: widget.anchor,
                bounds: bounds,
                room: room,
                atPoint: widget.atPoint,
                above: place?.above ?? false,
                leftward: place?.leftward ?? false,
                align: widget.align,
              ),
              child: LightMorph(
                visible: _open,
                onGone: _gone,
                alignment: place?.origin ?? Alignment.topCenter,
                child: _menu(context, room, live: true),
              ),
            ),
          ],
        ),
      );
    },
  );

  /// The menu's surface and its page: [live] for the one shown (the scope its items close it
  /// with, the keys, the menu's semantics); the unseen one measured only lays out the same.
  Widget _menu(BuildContext context, double room, {required bool live}) {
    final page = _pages.lastOrNull;
    final style = context.theme.popoverMenuStyle;
    final list = ConstrainedBox(
      constraints: BoxConstraints(minWidth: style.minWidth, maxWidth: style.maxWidth),
      child: MenuScroll(
        builder: (controller) => FItemGroup.merge(
          scrollController: controller,
          maxHeight: math.max(1, room - 2 * ToolbarMetrics.inset),
          intrinsicWidth: true,
          style: menuGroupStyle(context),
          children: [
            if (page != null)
              FItemGroup(
                children: [
                  FItem(
                    key: const Key('menu-back'),
                    prefix: const Icon(FLucideIcons.chevronLeft),
                    title: Text(page.title),
                    onPress: _pop,
                  ),
                ],
              ),
            ...?page?.groups,
            if (page == null) ...widget.menu,
          ],
        ),
      ),
    );
    final tokens = context.tokens;
    final surface = ToolbarPill(
      fill: tokens.ui.popover,
      shadows: tokens.shadow(ShadowSize.md),
      child: LightMorphPages(
        child: KeyedSubtree(
          key: ValueKey(_page),
          child: Builder(
            // The page leaving gives up the keys: its rows are no longer the menu's.
            builder: (context) => ExcludeFocus(
              excluding: LightMorphPages.isLeaving(context),
              child: Semantics(
                container: true,
                role: SemanticsRole.menu,
                child: FInheritedItemCallbacks(
                  hoverFocus: !_touch,
                  semanticsRole: SemanticsRole.menuItem,
                  child: list,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!live) return surface;
    return MenuScope(
      key: widget.menuKey,
      onClose: _close,
      onSubmenu: _push,
      child: FocusScope(
        node: _scope,
        onKeyEvent: _key,
        child: Listener(
          onPointerHover: (_) => _keys = false,
          onPointerDown: (_) => _keys = false,
          child: Semantics(container: true, onDismiss: _close, child: surface),
        ),
      ),
    );
  }
}
