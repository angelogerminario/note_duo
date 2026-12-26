// A note's keyboard has the app's look:
// dark when the app is, and it changes with the app while it's up.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// The look the keyboard was last asked for: by the connection, or a change to it.
String? keyboardLook(WidgetTester t) {
  for (final call in t.testTextInput.log.reversed) {
    final config = switch (call.method) {
      'TextInput.setClient' => (call.arguments as List)[1],
      'TextInput.updateConfig' => call.arguments,
      _ => null,
    };
    if (config is Map) return config['keyboardAppearance'] as String?;
  }
  return null;
}

void main() {
  editorTest('the keyboard is dark in a dark app, and turns light with it', 'A line', (t, h) async {
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();
    await caretAt(t, h.editor, 0);
    expect(h.editor.ime.attached, isTrue);
    expect(keyboardLook(t), 'Brightness.dark');

    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await t.pumpAndSettle();
    expect(keyboardLook(t), 'Brightness.light', reason: 'the keyboard up follows the theme');
    expect(h.editor.ime.attached, isTrue, reason: 'still the same connection');
  });

  editorTest('a light app asks for the light keyboard', 'A line', (t, h) async {
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await t.pumpAndSettle();
    await caretAt(t, h.editor, 0);
    expect(keyboardLook(t), 'Brightness.light');
  });
}
