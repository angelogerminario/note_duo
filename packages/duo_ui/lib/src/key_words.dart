import 'package:flutter/foundation.dart';

import 'main_key.dart';

/// [text] written with the Mac's keys ("⌘W", "⌥-click"), with this system's on Windows and Linux
/// ("Ctrl+W", "Alt+click"), those that differ by more than the modifier too (`AppKeys`: ⌘[ is Alt+←).
String keysInWords(String text, {TargetPlatform? platform}) {
  if (!usesCtrlKeys(platform ?? defaultTargetPlatform)) return text;
  return text.replaceAllMapped(_keys, (m) {
    final modifiers = m[1], key = m[2];
    if (modifiers == null) return _names[m[0]]!; // ↩ by itself
    if (_others['$modifiers$key'] case final other?) return other;
    return [
      if (modifiers.contains('⌘') || modifiers.contains('⌃')) 'Ctrl',
      if (modifiers.contains('⌥')) 'Alt',
      if (modifiers.contains('⇧')) 'Shift',
      ?_names[key] ?? key,
    ].join('+');
  });
}

/// Modifiers and the key after them ("⇧⌘T", "⌥-drag", "⌃Tab"), a modifier by itself, a named key.
/// ⌃ by itself is a chevron in some texts: left as it is.
final _keys = RegExp(
  r'(⌃(?=[A-Z0-9⌥⇧⌘↩⇥])[⌥⇧⌘]*|[⌥⇧⌘][⌃⌥⇧⌘]*)-?(Tab|click|drag|scroll|[A-Z0-9,.\[\]←→↑↓↩⇥⌫⌦])?|[↩⇥⌫⌦]',
);

const _names = {'↩': 'Enter', '⇥': 'Tab', '⌫': 'Backspace', '⌦': 'Del'};

const _others = {
  '⌘[': 'Alt+←',
  '⌘]': 'Alt+→',
  '⌃⌘S': 'Ctrl+Shift+S',
  '⌃1': 'Alt+1',
  '⌃2': 'Alt+2',
  '⌃3': 'Alt+3',
  '⌥⌘↑': 'Alt+↑',
  '⌥⌘↓': 'Alt+↓',
};
