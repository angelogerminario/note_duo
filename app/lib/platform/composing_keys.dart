import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// Text fields and input methods on Linux (ibus, fcitx, dead keys). Flutter's Linux embedder gives
// each key to the app first and to the input method only when the app leaves it: a Backspace, an
// arrow or a Return meant for what is being composed would act on the field instead, and the two
// would no longer agree on its text. (The other systems' input methods take their keys first.)

/// Leaves the keys to the input method while the focused text field is composing. The note does so
/// itself (`ImeBridge.wantsKeys`), as the terminal does. Linux only, at launch.
void leaveComposingKeys() {
  // The one place ahead of every focus node: an early key handler can take a key, not pass it by.
  // ignore: deprecated_member_use
  final keys = ServicesBinding.instance.keyEventManager;
  // ignore: deprecated_member_use
  final inner = keys.keyMessageHandler;
  // ignore: deprecated_member_use
  keys.keyMessageHandler = (message) => !fieldIsComposing() && (inner?.call(message) ?? false);
}

/// Whether the focused text field holds a word an input method hasn't finished.
bool fieldIsComposing() {
  final field = primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
  final composing = field?.textEditingValue.composing;
  return composing != null && composing.isValid && !composing.isCollapsed;
}
