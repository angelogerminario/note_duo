import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// [keys] as a menu or the palette prints it: the Mac's and iOS's symbols in their order
/// (⌃⌥⇧⌘N), elsewhere names joined by + (Ctrl+Shift+N, Ctrl+Enter).
String shortcutLabel(SingleActivator keys, {TargetPlatform? platform}) {
  final apple = switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.iOS => true,
    _ => false,
  };
  final key =
      (apple ? null : _keyWords[keys.trigger]) ??
      _keyNames[keys.trigger] ??
      keys.trigger.keyLabel.toUpperCase();
  if (apple) {
    return [if (keys.control) '⌃', if (keys.alt) '⌥', if (keys.shift) '⇧', if (keys.meta) '⌘', key].join();
  }
  return [
    if (keys.control) 'Ctrl',
    if (keys.alt) 'Alt',
    if (keys.shift) 'Shift',
    if (keys.meta) 'Meta',
    key,
  ].join('+');
}

/// Keys whose label isn't the character they type.
final _keyNames = {
  LogicalKeyboardKey.arrowLeft: '←',
  LogicalKeyboardKey.arrowRight: '→',
  LogicalKeyboardKey.arrowUp: '↑',
  LogicalKeyboardKey.arrowDown: '↓',
  LogicalKeyboardKey.enter: '↩',
  LogicalKeyboardKey.escape: 'Esc',
  LogicalKeyboardKey.backspace: '⌫',
  LogicalKeyboardKey.delete: '⌦',
  LogicalKeyboardKey.tab: '⇥',
  LogicalKeyboardKey.space: 'Space',
};

/// The keys whose symbol only Apple prints.
final _keyWords = {
  LogicalKeyboardKey.enter: 'Enter',
  LogicalKeyboardKey.backspace: 'Backspace',
  LogicalKeyboardKey.delete: 'Del',
  LogicalKeyboardKey.tab: 'Tab',
};
