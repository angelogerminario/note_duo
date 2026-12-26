import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A mouse on the note's text: Flutter's own tap-and-drag of its text fields (clicks counted, a drag
/// told how many came before it), for the mouse only. [onPress] is told as the button goes down;
/// where something in the note may want the click (a table's grip, an embed's button), only once
/// that one has let it go.
class MousePress extends StatelessWidget {
  const MousePress({
    super.key,
    required this.onPress,
    required this.onClick,
    required this.onDrag,
    required this.onDragEnd,
    required this.child,
  });

  final void Function(Offset global, int clicks) onPress;
  final void Function(Offset global, int clicks) onClick;
  final void Function(Offset global) onDrag;
  final VoidCallback onDragEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: {
      _Recognizer: GestureRecognizerFactoryWithHandlers<_Recognizer>(
        () => _Recognizer(debugOwner: this, supportedDevices: const {PointerDeviceKind.mouse}),
        (r) => r
          ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
          ..dragStartBehavior = DragStartBehavior.down // the drag is told from where the button went down
          ..onPress = onPress
          ..onTapUp = ((d) => onClick(d.globalPosition, d.consecutiveTapCount))
          ..onDragUpdate = ((d) => onDrag(d.globalPosition))
          ..onDragEnd = ((_) => onDragEnd())
          ..onCancel = onDragEnd,
      ),
    },
    child: child,
  );
}

class _Recognizer extends TapAndPanGestureRecognizer {
  _Recognizer({super.debugOwner, super.supportedDevices});

  void Function(Offset global, int clicks)? onPress;
  Offset _at = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _at = event.position;
  }

  @override
  void acceptGesture(int pointer) {
    invokeCallback<void>('onPress', () => onPress?.call(_at, consecutiveTapCount));
    super.acceptGesture(pointer);
  }
}
