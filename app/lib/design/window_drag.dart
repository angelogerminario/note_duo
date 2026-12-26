import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/window_chrome.dart';

/// Moves the window by its top [band] (the top of [child], in points), as a title bar does:
/// a mouse press that drags where nothing under it takes the drag (a tab does, to sort; the
/// tab strip's list doesn't, for a mouse), and a double click where nothing takes the clicks
/// (the system's title-bar action: zoom, minimize or nothing). Both lose to whatever is
/// under the pointer, so tabs and buttons in the band work as they do elsewhere, with no
/// delay: neither waits for a second click.
class WindowDragArea extends ConsumerWidget {
  const WindowDragArea({super.key, required this.band, required this.child});

  final double band;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chrome = ref.watch(windowChromeProvider);
    bool inBand(Offset local) => local.dy >= 0 && local.dy < band;
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        _BandPan: GestureRecognizerFactoryWithHandlers<_BandPan>(
          _BandPan.new,
          (pan) => pan
            ..inBand = inBand
            ..onStart = (_) => chrome.drag(),
        ),
        _BandDoubleClick: GestureRecognizerFactoryWithHandlers<_BandDoubleClick>(
          _BandDoubleClick.new,
          (clicks) => clicks
            ..inBand = inBand
            ..onDoubleClick = chrome.doubleClick,
        ),
      },
      child: child,
    );
  }
}

bool _nowhere(Offset _) => false;

/// A drag that starts in the band (a mouse's, or a finger's on a Windows touch screen).
class _BandPan extends PanGestureRecognizer {
  _BandPan() : super(supportedDevices: const {PointerDeviceKind.mouse, PointerDeviceKind.touch});

  bool Function(Offset local) inBand = _nowhere;

  @override
  bool isPointerAllowed(PointerEvent event) => inBand(event.localPosition) && super.isPointerAllowed(event);
}

/// Two clicks in the band, close in time and place, that nothing else took: it wins a
/// click's arena only when it's the one left (a button's or a tab's tap comes first, being
/// deeper), and it never holds the arena, so a tap under it isn't delayed.
class _BandDoubleClick extends OneSequenceGestureRecognizer {
  _BandDoubleClick() : super(supportedDevices: const {PointerDeviceKind.mouse});

  bool Function(Offset local) inBand = _nowhere;
  VoidCallback? onDoubleClick;

  Offset? _down;
  Duration? _downAt;

  /// The last click this won, when the next one may make it a double click.
  ({Offset at, Duration time})? _first;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      event.buttons == kPrimaryButton && inBand(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _down = event.position;
    _downAt = event.timeStamp;
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && (event.position - _down!).distance > kDoubleTapSlop) {
      _first = null;
      resolve(GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    super.acceptGesture(pointer);
    final at = _down, time = _downAt, first = _first;
    if (at == null || time == null) return;
    if (first != null &&
        time - first.time <= kDoubleTapTimeout &&
        (at - first.at).distance <= kDoubleTapSlop) {
      _first = null;
      if (onDoubleClick case final callback?) invokeCallback<void>('onDoubleClick', callback);
    } else {
      _first = (at: at, time: time);
    }
  }

  @override
  void rejectGesture(int pointer) {
    super.rejectGesture(pointer);
    _first = null; // something else took this click: no double click across it
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'window double click';
}
