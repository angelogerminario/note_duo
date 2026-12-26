import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show EdgeInsets;
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Dart side of the `vertical_bar` channel (ios/Runner/SceneDelegate.swift, internal 1091 and
// 1273): the folded iPhone Duo's camera, in the screen's corner. iOS hides its clock and battery
// there; the app's top bars stand beside the camera, in the room iOS gives them.

/// The edge the camera is by (iOS's `verticalBarEdge`).
enum CameraEdge { none, leading, trailing }

/// Where the camera is, and the room a top bar has beside it ([bar], from the window's edges:
/// clear of the camera and of a Live Activity round it).
@immutable
class CameraPlace {
  const CameraPlace(this.edge, this.bar);

  /// A device or a posture without a camera in a corner.
  static const none = CameraPlace(CameraEdge.none, EdgeInsets.zero);

  /// The channel's answer: the edge (0 none, 1 leading, 2 trailing), then the bar's left, top,
  /// right and bottom; [none] for anything else.
  factory CameraPlace.read(Object? message) => switch (message) {
    [final num edge, final num left, final num top, final num right, final num bottom]
        when edge == 1 || edge == 2 =>
      CameraPlace(
        edge == 1 ? CameraEdge.leading : CameraEdge.trailing,
        EdgeInsets.fromLTRB(left.toDouble(), top.toDouble(), right.toDouble(), bottom.toDouble()),
      ),
    _ => none,
  };

  final CameraEdge edge;
  final EdgeInsets bar;

  @override
  bool operator ==(Object other) => other is CameraPlace && other.edge == edge && other.bar == bar;

  @override
  int get hashCode => Object.hash(edge, bar);
}

abstract interface class VerticalBar {
  /// Whether the system's vertical bar may take its strip beside the page ([allowed]), or not.
  Future<void> allow(bool allowed);

  /// Where the camera is: now, then each time it or a top bar's room changes (a fold, a turn, a
  /// Live Activity).
  Stream<CameraPlace> camera();
}

/// No vertical bar (every device but iOS's; tests): nothing to ask.
final class NoVerticalBar implements VerticalBar {
  const NoVerticalBar();
  @override
  Future<void> allow(bool allowed) async {}
  @override
  Stream<CameraPlace> camera() => const Stream.empty();
}

/// iOS: the root view controller's.
final class ChannelVerticalBar implements VerticalBar {
  const ChannelVerticalBar();

  static const _channel = MethodChannel('noteduo/vertical_bar');

  @override
  Future<void> allow(bool allowed) async {
    try {
      await _channel.invokeMethod<void>('allow', allowed);
    } on Exception {
      // No channel (an older build): the system's bar stays as iOS puts it.
    }
  }

  @override
  Stream<CameraPlace> camera() {
    late final StreamController<CameraPlace> places;
    places = StreamController(
      onListen: () async {
        _channel.setMethodCallHandler((call) async {
          if (call.method == 'camera') places.add(CameraPlace.read(call.arguments));
        });
        try {
          final now = CameraPlace.read(await _channel.invokeMethod<Object>('camera'));
          if (!places.isClosed) places.add(now);
        } on Exception {
          // No channel (an older build): no camera in a corner.
        }
      },
      onCancel: () {
        _channel.setMethodCallHandler(null);
        unawaited(places.close());
      },
    );
    return places.stream;
  }
}

final verticalBarProvider = Provider<VerticalBar>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? const ChannelVerticalBar()
      : const NoVerticalBar(),
);
