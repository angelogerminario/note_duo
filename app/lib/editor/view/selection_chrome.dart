import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoTextMagnifier, cupertinoTextSelectionHandleControls;
import 'package:duo_ui/duo_ui.dart' show showContextMenuBy;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../model/editor_doc.dart';
import '../model/motion.dart';
import '../model/text_sel.dart';
import 'editor_actions.dart';
import 'touch_edit_menu.dart';

/// What the selection chrome needs from the editor.
abstract interface class ChromeHost {
  EditorDoc get doc;
  BuildContext get context;
  bool get hasFocus;
  RenderBox? get viewport;

  /// The keyboard window covers this selection (the system Copy/Cut act on the keyboard's text).
  bool keyboardCovers(TextSel selection);
  int? offsetAtGlobal(Offset global);
  Rect? caretRect(int offset);

  /// The caret rect of [offset] relative to its block (where the handle links are).
  Rect? localCaretRect(int offset);
  void select(TextSel selection, {bool pin, bool keepGoal, bool reveal});

  /// The pasteboard holds images or files and no text (the system Paste shows only for text).
  Future<bool> canPasteFiles();
  Future<void> paste();

  /// Scroll while the drag at [point] is near an edge; [onTick] re-applies it after each step.
  void autoScroll(Offset point, VoidCallback onTick);
  void stopAutoScroll();

  /// The block actions' menu at [at] (global), from the edit menu's "Block…".
  void showBlockActions(Rect at, {bool words});

  /// The note's editing: what is cut goes through it; the caret's grid table names the
  /// menu's "Table…".
  EditorCommands get commands;
}

/// iOS selection chrome drawn over the editor (internal EDITOR §4): handles that follow their blocks
/// through layer links (no lag while scrolling), the magnifier while dragging, and the system
/// edit menu (Copy gives the Markdown source; "Block…" opens the block actions). Android has the
/// same handles and magnifier, and the app's own menu with the same items (internal 1353).
class SelectionChrome {
  SelectionChrome(this.host);
  final ChromeHost host;

  final startLink = LayerLink();
  final endLink = LayerLink();
  Rect? _startRect, _endRect; // caret rects relative to their blocks
  final _magnifier = MagnifierController();
  final _magnifierInfo = ValueNotifier(MagnifierInfo.empty);
  late final _menu = SystemContextMenuController(onSystemHide: () => _menuShown = false);
  bool _menuShown = false;
  bool _menuBeforeScroll = false;
  int _ownMenus = 0;
  int? _dragFixed;
  Offset _dragGrab = Offset.zero;

  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;
  bool get _android => defaultTargetPlatform == TargetPlatform.android;

  /// Handles and the magnifier: the touch systems'.
  bool get _touch => _ios || _android;

  bool get handlesVisible =>
      _touch && host.hasFocus && !host.doc.selection.isCollapsed && _startRect != null && _endRect != null;

  void dispose() {
    _menu.dispose();
    _magnifier.hide();
    _magnifierInfo.dispose();
  }

  /// After layout: where the handles go. Returns true when they moved (rebuild needed).
  bool measure() {
    final s = host.doc.selection;
    final start = s.isCollapsed ? null : host.localCaretRect(s.start);
    final end = s.isCollapsed ? null : host.localCaretRect(s.end);
    if (start == _startRect && end == _endRect) return false;
    _startRect = start;
    _endRect = end;
    return true;
  }

  // MARK: Handles

  List<Widget> handles(BuildContext context) {
    if (!handlesVisible) return const [];
    return [
      _handle(context, TextSelectionHandleType.left, startLink, _startRect!, start: true),
      _handle(context, TextSelectionHandleType.right, endLink, _endRect!, start: false),
    ];
  }

  Widget _handle(
    BuildContext context,
    TextSelectionHandleType type,
    LayerLink link,
    Rect caret, {
    required bool start,
  }) {
    const pad = 14.0;
    final controls = cupertinoTextSelectionHandleControls;
    final anchor = controls.getHandleAnchor(type, caret.height);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: link,
        showWhenUnlinked: false,
        offset: caret.bottomLeft - anchor - const Offset(pad, pad),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (d) => _dragStart(start, d.globalPosition),
          onPanUpdate: (d) => _dragUpdate(d.globalPosition),
          onPanEnd: (_) => _dragEnd(),
          child: Padding(
            padding: const EdgeInsets.all(pad),
            child: controls.buildHandle(context, type, caret.height),
          ),
        ),
      ),
    );
  }

  void _dragStart(bool start, Offset finger) {
    final s = host.doc.selection;
    _dragFixed = start ? s.end : s.start;
    final caret = host.caretRect(start ? s.start : s.end);
    _dragGrab = caret == null ? Offset.zero : finger - caret.center;
    hideMenu();
  }

  void _dragUpdate(Offset finger) {
    final fixed = _dragFixed;
    final offset = host.offsetAtGlobal(finger - _dragGrab);
    if (fixed == null || offset == null || offset == fixed) return;
    host.select(TextSel(fixed, offset), reveal: false);
    showMagnifier(finger, offset);
    host.autoScroll(finger, () => _dragUpdate(finger));
  }

  void _dragEnd() {
    host.stopAutoScroll();
    _dragFixed = null;
    hideMagnifier();
    showMenuAfterLayout();
  }

  // MARK: Magnifier

  void showMagnifier(Offset finger, int offset) {
    if (!_touch) return;
    final caret = host.caretRect(offset);
    final viewport = host.viewport;
    if (caret == null || viewport == null) return;
    final bounds = viewport.localToGlobal(Offset.zero) & viewport.size;
    _magnifierInfo.value = MagnifierInfo(
      globalGesturePosition: finger,
      caretRect: caret,
      fieldBounds: bounds,
      currentLineBoundaries: Rect.fromLTRB(bounds.left, caret.top, bounds.right, caret.bottom),
    );
    if (!_magnifier.shown) {
      _magnifier.show(
        context: host.context,
        builder: (_) => CupertinoTextMagnifier(controller: _magnifier, magnifierInfo: _magnifierInfo),
      );
    }
  }

  void hideMagnifier() {
    if (_magnifier.shown) _magnifier.hide();
  }

  // MARK: Menu

  void showMenuAfterLayout() => WidgetsBinding.instance.addPostFrameCallback((_) => showMenu());

  void showMenu({bool pasteFiles = false}) {
    if (!host.hasFocus) return;
    if (!_android && (!_ios || !MediaQuery.supportsShowingSystemContextMenu(host.context))) return;
    final s = host.doc.selection;
    final a = host.caretRect(s.start), b = host.caretRect(s.end);
    if (a == null || b == null) return;
    final doc = host.doc;
    void selectAll() => host.select(TextSel(0, doc.text.length), reveal: false);
    if (_android) return _ownMenu(s, a, b, selectAll);
    final system = host.keyboardCovers(s);
    final paste = pasteFiles
        ? IOSSystemContextMenuItemDataCustom(title: 'Paste', onPressed: host.paste)
        : const IOSSystemContextMenuItemDataPaste();
    final items = <IOSSystemContextMenuItemData>[
      if (s.isCollapsed) ...[
        IOSSystemContextMenuItemDataCustom(
          title: 'Select',
          onPressed: () {
            host.select(wordAt(doc, s.head), reveal: false);
            showMenuAfterLayout();
          },
        ),
        IOSSystemContextMenuItemDataCustom(
          title: 'Select All',
          onPressed: () {
            selectAll();
            showMenuAfterLayout();
          },
        ),
        paste,
        IOSSystemContextMenuItemDataCustom(
          title: host.commands.caretTable == null ? 'Block…' : 'Table…',
          onPressed: () => host.showBlockActions(a),
        ),
      ] else ...[
        if (system)
          const IOSSystemContextMenuItemDataCut()
        else
          IOSSystemContextMenuItemDataCustom(title: 'Cut', onPressed: () => _copy(cut: true)),
        if (system)
          const IOSSystemContextMenuItemDataCopy()
        else
          IOSSystemContextMenuItemDataCustom(title: 'Copy', onPressed: _copy),
        paste,
        IOSSystemContextMenuItemDataCustom(
          title: 'Select All',
          onPressed: () {
            selectAll();
            showMenuAfterLayout();
          },
        ),
      ],
    ];
    _menu.showWithItems(s.isCollapsed ? a : a.expandToInclude(b), items);
    _menuShown = true;
    if (pasteFiles) return;
    // An image or a file to paste: the same menu again with our Paste (checked without reading
    // the pasteboard, so iOS asks nothing).
    host.canPasteFiles().then((yes) {
      if (yes && _menuShown && host.doc.selection == s) showMenu(pasteFiles: true);
    });
  }

  /// Android's: the app's menu about the selection. Its barrier takes the next tap, which only
  /// closes it, as every menu of the app's.
  void _ownMenu(TextSel s, Rect a, Rect b, VoidCallback selectAll) {
    _menuShown = true;
    // One closing as the next opens (an item that shows the menu again) leaves it shown.
    final shown = ++_ownMenus;
    showContextMenuBy(
      host.context,
      s.isCollapsed ? a : a.expandToInclude(b),
      touchEditMenu(
        collapsed: s.isCollapsed,
        inTable: host.commands.caretTable != null,
        select: () {
          host.select(wordAt(host.doc, s.head), reveal: false);
          showMenuAfterLayout();
        },
        selectAll: () {
          selectAll();
          showMenuAfterLayout();
        },
        cut: () => _copy(cut: true),
        copy: _copy,
        paste: host.paste,
        blockActions: () => host.showBlockActions(a),
      ),
    ).whenComplete(() {
      if (shown == _ownMenus) _menuShown = false;
    });
  }

  void _copy({bool cut = false}) => host.commands.copy(cut: cut);

  bool get menuShown => _menuShown;

  void hideMenu() {
    if (!_menuShown) return;
    _menuShown = false;
    _menu.hide();
  }

  /// iOS hides the menu while scrolling and brings it back after.
  bool onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null && _menuShown) {
      _menuBeforeScroll = true;
      hideMenu();
    } else if (n is ScrollEndNotification && _menuBeforeScroll) {
      _menuBeforeScroll = false;
      showMenuAfterLayout();
    }
    return false;
  }
}
