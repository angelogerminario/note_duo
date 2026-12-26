// Texts written with the Mac's keys (What's New, the test vault), told with Windows' and Linux's.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String words(String text) => keysInWords(text, platform: TargetPlatform.windows);

  test('modifiers and their key, in Windows’ order', () {
    for (final (mac, other) in [
      ('⌘W closes a tab', 'Ctrl+W closes a tab'),
      ('⇧⌘T', 'Ctrl+Shift+T'),
      ('⌥-click a link', 'Alt+click a link'),
      ('⌃Tab', 'Ctrl+Tab'),
      ('⌘, opens Settings', 'Ctrl+, opens Settings'),
      ('press ↩', 'press Enter'),
      ('⌘↩', 'Ctrl+Enter'),
    ]) {
      expect(words(mac), other);
    }
  });

  test('keys that differ by more than the modifier are the app’s own there', () {
    expect(words('⌘[ and ⌘]'), 'Alt+← and Alt+→');
    expect(words('⌃⌘S'), 'Ctrl+Shift+S');
    expect(words('⌃1'), 'Alt+1');
  });

  test('other text, and Apple’s systems, stay as they are', () {
    const text = 'Paper → 1.5 cm, a^b, C# & D';
    expect(words(text), text);
    expect(keysInWords('⇧⌘T', platform: TargetPlatform.macOS), '⇧⌘T');
  });

  test('named keys are words off Apple’s systems', () {
    const enter = SingleActivator(LogicalKeyboardKey.enter, control: true);
    expect(shortcutLabel(enter, platform: TargetPlatform.windows), 'Ctrl+Enter');
  });
}
