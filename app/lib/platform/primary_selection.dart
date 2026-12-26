import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// Linux's second clipboard, the primary selection: what was last selected with the mouse, in any
// app, which a middle click pastes. The `pasteboard` channel (linux/runner/pasteboard.cc) reads and
// sets it; it leaves Copy's own clipboard alone.

const _channel = MethodChannel('noteduo/pasteboard');

Future<String?> _read() async {
  try {
    return await _channel.invokeMethod<String>('primary');
  } on MissingPluginException {
    return null;
  }
}

Future<void> _set(String text) async {
  try {
    await _channel.invokeMethod<void>('setPrimary', text);
  } on MissingPluginException {
    // A desktop without one.
  }
}

/// [child]'s text under Linux's rules for the mouse: what it selects ([selected], asked as the
/// button goes up) is the primary selection, and a middle click pastes that ([onPaste]). Elsewhere
/// only the child.
class PrimarySelectionArea extends StatefulWidget {
  const PrimarySelectionArea({super.key, required this.selected, required this.onPaste, required this.child});

  /// The text selected now; null or empty for none.
  final String? Function() selected;
  final void Function(String text, Offset global) onPaste;
  final Widget child;

  @override
  State<PrimarySelectionArea> createState() => _PrimarySelectionAreaState();
}

class _PrimarySelectionAreaState extends State<PrimarySelectionArea> {
  /// The button that is down, and where.
  (int, Offset)? _down;

  void _up(PointerUpEvent event) {
    final down = _down;
    _down = null;
    if (down == null) return;
    if (down.$1 == kPrimaryMouseButton) {
      final text = widget.selected();
      if (text != null && text.isNotEmpty) unawaited(_set(text));
    } else if (down.$1 == kMiddleMouseButton && (event.position - down.$2).distance < kTouchSlop) {
      unawaited(_paste(event.position));
    }
  }

  Future<void> _paste(Offset at) async {
    final text = await _read();
    if (mounted && text != null && text.isNotEmpty) widget.onPaste(text, at);
  }

  @override
  Widget build(BuildContext context) => defaultTargetPlatform != TargetPlatform.linux
      ? widget.child
      : Listener(
          onPointerDown: (e) => _down = e.kind == PointerDeviceKind.mouse ? (e.buttons, e.position) : null,
          onPointerUp: _up,
          onPointerCancel: (_) => _down = null,
          child: widget.child,
        );
}
