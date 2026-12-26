import 'package:duo_ui/duo_ui.dart' show isMainKeyPressed;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../model/editor_doc.dart';
import '../model/editor_link.dart';
import '../model/motion.dart';
import '../model/text_sel.dart';
import 'link_host.dart' show LinkPlace;
import 'mouse_press.dart';
import 'selection_chrome.dart';

/// What the editor's gestures ask of it.
abstract interface class GestureHost {
  EditorDoc get doc;
  bool get canEdit;
  bool get hasFocus;
  SelectionChrome get chrome;

  /// The width of a finger's slop (two taps this close are a double tap).
  double get slop;
  int? offsetAtGlobal(Offset global);

  /// The task whose box (a finger's height around it) is under [global].
  int? taskAt(Offset global);
  void toggleTask(int id);

  /// The callout whose fold chevron is under [global]; a tap folds or unfolds it.
  int? foldAt(Offset global);
  void toggleFold(int id);

  /// The link under [global] a tap opens (not one being edited at the caret), or null.
  EditorLink? linkAt(Offset global);
  void openLink(EditorLink link, {LinkPlace place = LinkPlace.tap});

  /// A long press on a link: its preview and actions.
  void showLinkMenu(EditorLink link, Offset at);

  /// Takes the focus, or shows the keyboard again when it was dismissed.
  void focus();
  void select(TextSel selection, {bool pin, bool keepGoal, bool reveal});
  void autoScroll(Offset point, VoidCallback onTick);
  void stopAutoScroll();
  void showBlockActions(Rect at, {bool words});
}

/// The editor's pointer gestures (internal EDITOR §3's table): a tap places the caret (or toggles a
/// task's box, or the edit menu on the caret; a link opens, ⌘-click in a new tab, ⌥-click beside), a
/// double tap selects a word, a long press drags the caret under the magnifier (on a link: its menu; on
/// Android it selects the word and the drag extends it, internal 1353). A mouse places the caret as it
/// goes down and selects as it moves, by words after a double click, by paragraphs after a triple one
/// ([MousePress]); a shift-click extends, a right click opens the block actions, on a link its menu.
class EditorGestures extends StatefulWidget {
  const EditorGestures({super.key, required this.host, required this.child});

  final GestureHost host;
  final Widget child;

  @override
  State<EditorGestures> createState() => _EditorGesturesState();
}

class _EditorGesturesState extends State<EditorGestures> {
  (DateTime, Offset)? _lastTap;

  /// The long press began on a link: its menu is open, the press drags nothing.
  var _linkPress = false;

  /// Android's long press: the word it selected, which its drag extends.
  TextSel? _pressWord;

  static const _doubleTapTime = Duration(milliseconds: 300);

  GestureHost get host => widget.host;

  /// What a tap at [global] does instead of placing the caret: folds, checks a task, opens a link.
  VoidCallback? _targetAt(Offset global) {
    if (host.foldAt(global) case final id?) return () => host.toggleFold(id);
    final task = host.canEdit ? host.taskAt(global) : null;
    if (task != null) return () => host.toggleTask(task);
    final keys = HardwareKeyboard.instance;
    if (keys.isShiftPressed) return null;
    return switch (host.linkAt(global)) {
      null => null,
      final link => () => host.openLink(
        link,
        place: isMainKeyPressed
            ? LinkPlace.newTab
            : keys.isAltPressed
            ? LinkPlace.beside
            : LinkPlace.tap,
      ),
    };
  }

  void _tapUp(TapUpDetails details) {
    if (_targetAt(details.globalPosition) case final target?) {
      _lastTap = null;
      return target();
    }
    final doc = host.doc;
    final offset = host.offsetAtGlobal(details.globalPosition) ?? doc.text.length;
    final now = DateTime.now();
    final last = _lastTap;
    final double =
        last != null &&
        now.difference(last.$1) < _doubleTapTime &&
        (details.globalPosition - last.$2).distance < host.slop;
    _lastTap = (now, details.globalPosition);
    final s = doc.selection;
    final onCaret = host.hasFocus && s.isCollapsed && s.head == offset && !double;
    host.focus();
    final extend = HardwareKeyboard.instance.isShiftPressed;
    if (extend) return host.select(TextSel(s.anchor, offset), reveal: false);
    // Tapping the caret toggles the edit menu, as in iOS text views.
    if (onCaret) return host.chrome.menuShown ? host.chrome.hideMenu() : host.chrome.showMenu();
    host.chrome.hideMenu();
    host.select(double ? wordAt(doc, offset) : TextSel.collapsed(offset), pin: true, reveal: false);
    if (double) host.chrome.showMenuAfterLayout();
  }

  void _longPressStart(Offset global) {
    if (host.linkAt(global) case final link?) {
      _linkPress = true;
      return host.showLinkMenu(link, global);
    }
    _pressWord = null;
    final offset = host.offsetAtGlobal(global);
    if (defaultTargetPlatform == TargetPlatform.android && offset != null) {
      final word = wordAt(host.doc, offset);
      if (!word.isCollapsed) _pressWord = word;
    }
    _longPress(global);
  }

  void _longPress(Offset global, {bool end = false}) {
    final chrome = host.chrome;
    if (end) {
      host.stopAutoScroll();
      chrome.hideMagnifier();
      return chrome.showMenuAfterLayout();
    }
    if (!host.hasFocus) host.focus();
    chrome.hideMenu();
    final offset = host.offsetAtGlobal(global);
    if (offset == null) return;
    host.select(switch (_pressWord) {
      null => TextSel.collapsed(offset),
      final word when offset < word.start => TextSel(word.end, offset),
      final word => TextSel(word.start, offset > word.end ? offset : word.end),
    }, reveal: false);
    chrome.showMagnifier(global, offset);
    host.autoScroll(global, () => _longPress(global));
  }

  // MARK: The mouse

  /// What the mouse went down on instead of text ([_targetAt]): the click's, on release.
  VoidCallback? _target;

  /// The clicks so far (1 selects by letters, 2 by words, 3 by paragraphs), and what the last one took.
  int _clicks = 1;
  TextSel? _base;

  /// The click is on the caret itself: it shows the edit menu, or hides it.
  bool _onCaret = false;

  TextSel _unitAt(int offset) => switch (_clicks) {
    1 => TextSel.collapsed(offset),
    2 => wordAt(host.doc, offset),
    _ => paragraphAt(host.doc, offset),
  };

  void _mouseDown(Offset global, int clicks) {
    _target = _targetAt(global);
    _clicks = clicks;
    final offset = host.offsetAtGlobal(global) ?? host.doc.text.length, s = host.doc.selection;
    final extend = HardwareKeyboard.instance.isShiftPressed;
    _base = extend ? TextSel.collapsed(s.anchor) : _unitAt(offset);
    if (_target != null) return;
    _onCaret = clicks == 1 && !extend && host.hasFocus && s.isCollapsed && s.head == offset;
    host.focus();
    if (extend) return host.select(TextSel(s.anchor, offset), reveal: false);
    if (_onCaret) return;
    host.chrome.hideMenu();
    host.select(_base!, pin: true, reveal: false);
  }

  void _mouseClick(Offset global, int clicks) {
    if (_target case final target?) return target();
    if (_onCaret) return host.chrome.menuShown ? host.chrome.hideMenu() : host.chrome.showMenu();
    if (clicks > 1) host.chrome.showMenuAfterLayout();
  }

  /// The button held and moved: from what the click took to the letter, word or paragraph there.
  void _mouseDrag(Offset global) {
    final base = _base, offset = host.offsetAtGlobal(global);
    if (base == null || offset == null) return;
    if (!host.hasFocus) host.focus(); // it began on a link
    host.chrome.hideMenu();
    final unit = _unitAt(offset);
    host.select(
      unit.start < base.start
          ? TextSel(base.end, unit.start)
          : TextSel(base.start, unit.end > base.end ? unit.end : base.end),
      reveal: false,
    );
    host.autoScroll(global, () => _mouseDrag(global));
  }

  /// A right click outside the selection moves the caret there first, as text views do.
  void _secondaryTap(TapUpDetails d) {
    final offset = host.offsetAtGlobal(d.globalPosition);
    final s = host.doc.selection;
    final selected = !s.isCollapsed && offset != null && offset >= s.start && offset <= s.end;
    if (!selected) {
      if (host.linkAt(d.globalPosition) case final link?) return host.showLinkMenu(link, d.globalPosition);
    }
    host.focus();
    if (offset != null && (offset < s.start || offset > s.end)) {
      host.select(TextSel.collapsed(offset), reveal: false);
    }
    host.showBlockActions(d.globalPosition & Size.zero, words: true);
  }

  static const _fingers = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onSecondaryTapUp: _secondaryTap,
    child: GestureDetector(
      supportedDevices: _fingers,
      onTapUp: _tapUp,
      onLongPressStart: (d) => _longPressStart(d.globalPosition),
      onLongPressMoveUpdate: (d) {
        if (!_linkPress) _longPress(d.globalPosition);
      },
      onLongPressEnd: (d) {
        if (_linkPress) {
          _linkPress = false;
          return;
        }
        _longPress(d.globalPosition, end: true);
      },
      child: MousePress(
        onPress: _mouseDown,
        onClick: _mouseClick,
        onDrag: _mouseDrag,
        onDragEnd: host.stopAutoScroll,
        child: widget.child,
      ),
    ),
  );
}
