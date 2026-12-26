import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'app_screen.dart';

/// The keys of the commands the palette shows (the workspace's key bindings use them too): ⌘'s on
/// Apple's systems, Ctrl's on Windows and Linux ([mainKey]), where a few follow those systems'
/// habits instead (internal 1331).
abstract final class AppKeys {
  static SingleActivator get newNote => mainKey(LogicalKeyboardKey.keyN);
  static SingleActivator get quickOpen => mainKey(LogicalKeyboardKey.keyO);
  static SingleActivator get palette => mainKey(LogicalKeyboardKey.keyP);
  static SingleActivator get newTab => mainKey(LogicalKeyboardKey.keyT);
  static SingleActivator get closeTab => mainKey(LogicalKeyboardKey.keyW);
  static SingleActivator get reopenTab => mainKey(LogicalKeyboardKey.keyT, shift: true);

  /// ⌘[ and ⌘]; Alt+← and Alt+→ on Windows and Linux, as in their browsers and file managers.
  static SingleActivator get back => systemKey(
    const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true),
    other: const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true),
  );
  static SingleActivator get forward => systemKey(
    const SingleActivator(LogicalKeyboardKey.bracketRight, meta: true),
    other: const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true),
  );
  static SingleActivator get home => mainKey(LogicalKeyboardKey.keyH, shift: true);
  static const nextTab = SingleActivator(LogicalKeyboardKey.tab, control: true);
  static const previousTab = SingleActivator(LogicalKeyboardKey.tab, control: true, shift: true);

  /// ⌃⌘S (the Mac's own for a sidebar); Ctrl+Shift+S on Windows and Linux.
  static SingleActivator get sidebar => systemKey(
    const SingleActivator(LogicalKeyboardKey.keyS, control: true, meta: true),
    other: const SingleActivator(LogicalKeyboardKey.keyS, control: true, shift: true),
  );

  /// ⌥⌘T, the Mac's own for a toolbar; none on Windows and Linux, whose Ctrl+Alt+T is a terminal's.
  static SingleActivator? get toolbar => usesCtrlKeys(defaultTargetPlatform)
      ? null
      : const SingleActivator(LogicalKeyboardKey.keyT, alt: true, meta: true);
  static SingleActivator get settings => mainKey(LogicalKeyboardKey.comma);
  static SingleActivator get find => mainKey(LogicalKeyboardKey.keyF);
  static SingleActivator get findNext => mainKey(LogicalKeyboardKey.keyG);
  static SingleActivator get findPrevious => mainKey(LogicalKeyboardKey.keyG, shift: true);

  /// ⌘1–⌘8: that tab; ⌘9: the last one.
  static SingleActivator tab(int number) => mainKey(_digits[number - 1]);

  /// ⌃1–⌃3: Notes, To-do, Calendar (internal 896); Alt+1–Alt+3 on Windows and Linux, where
  /// Ctrl's are the tabs'.
  static SingleActivator screen(int number) => systemKey(
    SingleActivator(_digits[number - 1], control: true),
    other: SingleActivator(_digits[number - 1], alt: true),
  );

  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];

  /// The key of each command that has one, by its id (`appCommands`): the palette and the menus show
  /// it, the workspace binds it.
  static Map<String, SingleActivator> get commands => {
    'app.newNote': newNote,
    'app.quickOpen': quickOpen,
    'app.find': find,
    'app.home': home,
    'app.newTab': newTab,
    'app.closeTab': closeTab,
    'app.reopenTab': reopenTab,
    'app.nextTab': nextTab,
    'app.previousTab': previousTab,
    'app.back': back,
    'app.forward': forward,
    'app.sidebar': sidebar,
    'app.toolbar': ?toolbar,
    'app.settings': settings,
    for (final s in AppScreen.values) s.command: s.key,
  };
}
