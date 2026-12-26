import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// The Insert panel's place at the bottom of the screen, and its swap with the keyboard. It opens at
/// the height the keyboard had, behind it as it goes, and stays until the keyboard is back over it:
/// nothing above moves either way. Without a keyboard on screen (a hardware one, a Mac) it rises by
/// itself, and the keys go on typing.
class InsertSwap extends ChangeNotifier {
  InsertSwap({required this.hideKeyboard, required this.showKeyboard});

  /// Takes the keyboard away, or brings it back, the note still being edited.
  final VoidCallback hideKeyboard, showKeyboard;

  /// Lower than this it is a hardware keyboard's bar of shortcuts, not a keyboard.
  static const _keyboardLeast = 150.0;

  /// How long the keyboard may take to come back; past it there is none (a hardware one).
  static const _wait = Duration(milliseconds: 700);

  double _height = 0, _screen = 0;
  bool _open = false, _callouts = false, _swapped = false;
  Timer? _waiting;

  /// The panel's height over the screen's bottom; 0: not there.
  double get height => _height;

  /// Whether it can be used; false too while it waits for the keyboard to cover it.
  bool get open => _open;

  /// Whether it took the keyboard's place: as wide as the screen, as the keyboard was.
  bool get swapped => _swapped;

  /// Whether it shows the callouts, a page of its own; as it was while it leaves.
  bool get callouts => _callouts;
  set callouts(bool value) {
    if (value == _callouts) return;
    _callouts = value;
    notifyListeners();
  }

  /// Opens it in place of the [keyboard] (its height; 0: none), else as high as its own [content],
  /// never over half of the [screen]'s height.
  void show({required double keyboard, required double content, required double screen}) {
    if (_open) return;
    // Opened again before the keyboard was back: at the height it has.
    final held = _waiting != null;
    _waiting?.cancel();
    _waiting = null;
    _open = true;
    _callouts = false;
    _screen = screen;
    if (!held) {
      _swapped = keyboard > _keyboardLeast;
      _height = _swapped ? keyboard : math.min(content, screen / 2);
    }
    if (_swapped) hideKeyboard();
    notifyListeners();
  }

  /// Gives its place back to the keyboard.
  void hide() {
    if (!_open) return;
    _open = false;
    if (_swapped) {
      _waiting = Timer(_wait, _gone);
      showKeyboard();
      notifyListeners();
    } else {
      _gone();
    }
  }

  /// The keyboard is [height] high now, on a screen [screen] high.
  void keyboardIs(double height, {required double screen}) {
    if (_waiting != null && height >= _height - 1) return _gone();
    if (screen == _screen) return;
    _screen = screen; // turned or folded under it
    if (_height <= screen / 2) return;
    _height = screen / 2;
    notifyListeners();
  }

  /// The note isn't edited any more: it goes with the keyboard.
  void drop() {
    if (_height > 0) _gone();
  }

  void _gone() {
    _waiting?.cancel();
    _waiting = null;
    _open = false;
    _height = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _waiting?.cancel();
    super.dispose();
  }
}
