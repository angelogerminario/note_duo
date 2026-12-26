// A shortcut as the palette prints it: the Mac's symbols in their order, names elsewhere.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const newNote = SingleActivator(LogicalKeyboardKey.keyN, meta: true);
  const all = SingleActivator(LogicalKeyboardKey.keyK, meta: true, shift: true, alt: true, control: true);
  const back = SingleActivator(LogicalKeyboardKey.arrowLeft, meta: true);
  const settings = SingleActivator(LogicalKeyboardKey.comma, meta: true);

  test('Apple platforms: symbols, ⌃⌥⇧⌘ order', () {
    for (final platform in [TargetPlatform.macOS, TargetPlatform.iOS]) {
      expect(shortcutLabel(newNote, platform: platform), '⌘N');
      expect(shortcutLabel(all, platform: platform), '⌃⌥⇧⌘K');
      expect(shortcutLabel(back, platform: platform), '⌘←');
      expect(shortcutLabel(settings, platform: platform), '⌘,');
    }
  });

  test('elsewhere: names joined by +', () {
    const save = SingleActivator(LogicalKeyboardKey.keyS, control: true, shift: true);
    expect(shortcutLabel(save, platform: TargetPlatform.windows), 'Ctrl+Shift+S');
    expect(shortcutLabel(back, platform: TargetPlatform.linux), 'Meta+←');
  });
}
