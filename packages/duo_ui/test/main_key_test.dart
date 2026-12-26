import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String label(SingleActivator k, TargetPlatform p) => shortcutLabel(k, platform: p);

  test('the main key: ⌘ on Apple’s systems, Ctrl on Windows and Linux', () {
    String n(TargetPlatform p) => label(mainKey(LogicalKeyboardKey.keyN, shift: true, platform: p), p);
    expect(n(TargetPlatform.macOS), '⇧⌘N');
    expect(n(TargetPlatform.iOS), '⇧⌘N');
    expect(n(TargetPlatform.windows), 'Ctrl+Shift+N');
    expect(n(TargetPlatform.linux), 'Ctrl+Shift+N');
  });

  test('a key with another habit elsewhere', () {
    SingleActivator back(TargetPlatform p) => systemKey(
      const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true),
      other: const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true),
      platform: p,
    );
    expect(label(back(TargetPlatform.macOS), TargetPlatform.macOS), '⌘[');
    expect(label(back(TargetPlatform.windows), TargetPlatform.windows), 'Alt+←');
  });

  test('Android: Ctrl beside ⌘, but never over a key already bound', () {
    const bindings = <ShortcutActivator, String>{
      SingleActivator(LogicalKeyboardKey.keyN, meta: true): 'new',
      SingleActivator(LogicalKeyboardKey.digit1, meta: true): 'tab',
      SingleActivator(LogicalKeyboardKey.digit1, control: true): 'screen',
    };
    final android = withCtrlToo(bindings, platform: TargetPlatform.android);
    String? run(LogicalKeyboardKey key) => android.entries
        .where((e) => e.key is SingleActivator)
        .where((e) => (e.key as SingleActivator).trigger == key && (e.key as SingleActivator).control)
        .map((e) => e.value)
        .single;
    expect(run(LogicalKeyboardKey.keyN), 'new');
    expect(run(LogicalKeyboardKey.digit1), 'screen');
    expect(withCtrlToo(bindings, platform: TargetPlatform.macOS), same(bindings));
  });
}
