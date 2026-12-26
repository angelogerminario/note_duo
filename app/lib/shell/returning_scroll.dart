import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A page's scroll controller that comes back to where the page was left ([initialScrollOffset])
/// even when the page's parts come a few frames late. Until the page is that long its place waits
/// there; iOS's scrolling would take a place past the end for an overscroll and spring back toward
/// the top (Home's Recent and Files, read again as it comes back). A touch
/// stops the wait, and so do [patience] frames without the page growing that long.
class ReturningScrollController extends ScrollController {
  ReturningScrollController({super.initialScrollOffset, this.patience = 30});

  /// Frames the place waits for the page before it gives up and comes back within it.
  final int patience;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _ReturningPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
    patience: patience,
  );
}

class _ReturningPosition extends ScrollPositionWithSingleContext {
  _ReturningPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
    required this.patience,
  }) : _waiting = (initialPixels ?? 0) > 0;

  final int patience;
  bool _waiting, _checking = false, _gone = false;
  int _frames = 0;

  bool get _short => hasContentDimensions && hasPixels && pixels > maxScrollExtent;

  @override
  void applyNewDimensions() {
    if (_waiting && _short) {
      context.setCanDrag(physics.shouldAcceptUserOffset(this));
      _checkNextFrame();
      return;
    }
    _waiting = false;
    super.applyNewDimensions();
  }

  @override
  void beginActivity(ScrollActivity? newActivity) {
    if (newActivity is! IdleScrollActivity) _waiting = false;
    super.beginActivity(newActivity);
  }

  void _checkNextFrame() {
    if (_checking) return;
    _checking = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _checking = false;
        if (_gone || !_waiting) return;
        if (!_short) {
          _waiting = false;
        } else if (++_frames >= patience) {
          _waiting = false;
          goBallistic(0);
        } else {
          _checkNextFrame();
        }
      })
      ..scheduleFrame();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}
