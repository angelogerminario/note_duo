import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FButtonStyleDelta;

import 'window_caption.dart';

/// The corner of the screen the camera is in (the iPhone Duo's); none on other devices.
enum CameraCorner { none, left, right }

/// A phone's top bar, the same on every screen ([height] high, its buttons [rowButton]): right under the
/// status bar. Home's vault, To-do's and Calendar's titles, a note's ‹ and ⋯, a pushed page's ‹ and
/// title are in it, all on one line ([middleOf]).
///
/// With the camera in a corner ([corner], the folded Duo, whose clock and battery the app hides) it is
/// the camera's own row: the bars stand beside the camera ([inRowOf]) in the room the system gives a top
/// bar there ([bar], which a Live Activity narrows), on the camera's line.
class TopBand extends StatelessWidget {
  const TopBand({super.key, this.corner = CameraCorner.none, this.bar, required this.child});

  /// Where the camera is (asked of iOS: the app's `shell/camera_corner.dart`).
  final CameraCorner corner;

  /// The room a top bar [rowButton] tall has beside the camera, in the window; null without a
  /// camera in a corner.
  final Rect? bar;
  final Widget child;

  /// Under the camera's row, and from the screen's edges to a button on its own.
  static const margin = 12.0;

  /// The bar's buttons: iOS's least.
  static const rowButton = 44.0;

  /// The bar: its buttons and a little room.
  static const height = 48.0;

  static _TopBandScope? _scope(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TopBandScope>();

  /// Where the camera is (the Duo, folded or not); a phone's page puts its tools up that edge.
  static CameraCorner cornerOf(BuildContext context) => _scope(context)?.corner ?? CameraCorner.none;

  /// A top bar's room beside the camera while the window is upright; null where there is none.
  static Rect? _barOf(BuildContext context) {
    final scope = _scope(context);
    if (scope == null || scope.corner == CameraCorner.none) return null;
    final size = MediaQuery.sizeOf(context);
    return size.height > size.width ? scope.bar : null;
  }

  /// Whether the band is the camera's row at the screen's top, beside it.
  static bool inRowOf(BuildContext context) =>
      _barOf(context) != null && MediaQuery.paddingOf(context).top > 0;

  /// The bar's height; beside the camera its room there and a [margin] under it.
  static double heightOf(BuildContext context) => switch (_barOf(context)) {
    final bar? => math.max(bar.bottom + margin, height),
    null => height,
  };

  /// Where the band starts: at the screen's top beside the camera, else under the status bar's row.
  static double topOf(BuildContext context) => inRowOf(context) ? 0 : MediaQuery.paddingOf(context).top;

  /// Where the band ends: a page under it starts here.
  static double bottomOf(BuildContext context) => topOf(context) + heightOf(context);

  /// The band's line: the camera's beside it, else the band's middle.
  static double middleOf(BuildContext context) =>
      _barOf(context)?.center.dy ?? topOf(context) + heightOf(context) / 2;

  /// The camera's room in the band's row, measured from the edges of the [TopBandBox] it is in (a
  /// drawer) or the screen's; a Live Activity's too.
  static EdgeInsets cameraRoomOf(BuildContext context) {
    if (!inRowOf(context)) return EdgeInsets.zero;
    final bar = _barOf(context)!;
    final screen = MediaQuery.sizeOf(context).width;
    final box = context.dependOnInheritedWidgetOfExactType<TopBandBox>();
    final left = box?.left ?? 0, right = box == null ? screen : left + box.width;
    // The bar's other end stands a hair in from the edge: the rows' own margins are more.
    double room(double value) => value > margin ? value : 0;
    return EdgeInsets.only(left: room(bar.left - left), right: room(right - bar.right));
  }

  /// The room a computer's window buttons take at each end of the row, in a narrow window ([CaptionRoom]).
  static EdgeInsets captionRoomOf(BuildContext context) {
    final room = CaptionRoom.maybeOf(context);
    return EdgeInsets.only(left: room?.leading ?? 0, right: room?.trailing ?? 0);
  }

  /// The band's room for a row laid from the screen's edges: its top (its line in its middle
  /// with [rowHeightOf]) and its sides (the safe area's, the camera's in its row, the window's buttons').
  static EdgeInsets paddingOf(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final camera = cameraRoomOf(context), caption = captionRoomOf(context);
    return EdgeInsets.fromLTRB(
      safe.left + camera.left + caption.left,
      bottomOf(context) - rowHeightOf(context),
      safe.right + camera.right + caption.right,
      0,
    );
  }

  /// The height of a row under [paddingOf]'s top: its middle is the band's line.
  static double rowHeightOf(BuildContext context) => 2 * (bottomOf(context) - middleOf(context));

  /// A band button's icon: 22 points at 44, growing with the button.
  static double iconFor(double button) => (button / 2).clamp(22.0, 28.0).toDouble();

  /// forui's ghost icon button at [size] points, its icon free of forui's padding.
  static FButtonStyleDelta buttonStyle(double size) => .delta(
    iconContentStyle: .delta(
      constraints: BoxConstraints.tight(Size.square(size)),
      padding: const .value(EdgeInsets.zero),
    ),
  );

  @override
  Widget build(BuildContext context) => _TopBandScope(corner: corner, bar: bar, child: child);
}

class _TopBandScope extends InheritedWidget {
  const _TopBandScope({required this.corner, required this.bar, required super.child});

  final CameraCorner corner;
  final Rect? bar;

  @override
  bool updateShouldNotify(_TopBandScope old) => old.corner != corner || old.bar != bar;
}

/// A part of the screen laid out on its own, [left] from the screen's left edge and [width]
/// wide (a drawer): [TopBand.cameraRoomOf] measures the camera's room from its edges.
class TopBandBox extends InheritedWidget {
  const TopBandBox({super.key, required this.left, required this.width, required super.child});

  final double left, width;

  @override
  bool updateShouldNotify(TopBandBox old) => old.left != left || old.width != width;
}
