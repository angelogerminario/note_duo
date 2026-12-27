import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The window's own title bar folded into the app's top band (internal DESIGN §9, Window chrome):
/// the desktop runner hides its title and lays the content under it, and the app moves and
/// zooms the window itself. The Mac's runner answers on `noteduo/window`
/// (macos/Runner/WindowChrome.swift); a Windows or Linux runner would answer the same calls.
///
/// - `layout` {height, centerY}: the band is `height` points tall and the window's buttons
///   centre on `centerY`. Answers {start, end} (where the Mac's buttons now sit, from the
///   window's left), {} when the app draws the buttons, or nothing: the window keeps its
///   title bar.
/// - `drag`: the window follows the mouse (a press in the band became a drag).
/// - `doubleClick`: what the system does for a double click on a title bar (zoom, minimize,
///   nothing: the user's setting).
/// - `dark` (bool): how a title bar the window keeps looks, as the app does (Windows').
/// - `minimize`, `maximize` (and back), `close`: the app's own window buttons. Windows has only `close`.
/// - From the runner: `fullScreen` (bool), when the window enters or leaves full screen.
abstract interface class WindowChrome {
  /// Whether this platform's runner can fold its title bar into the app's (desktop only).
  bool get supported;

  /// Lays the window's buttons out for the band; null when the window keeps its title bar.
  Future<WindowButtons?> layout({required double height, required double centerY});

  /// The title bar the window keeps is dark, or light, as the app is.
  Future<void> dark(bool dark);

  Future<void> drag();
  Future<void> doubleClick();
  Future<void> minimize();
  Future<void> maximize();
  Future<void> close();

  /// The window entered (true) or left (false) full screen.
  Stream<bool> get fullScreen;
}

/// Where the window's own buttons sit along the band, in points from the window's left; null
/// when the app draws them ([start] and [end] are then unknown to the runner).
@immutable
final class WindowButtons {
  const WindowButtons({this.start, this.end});

  final double? start;
  final double? end;
}

final windowChromeProvider = Provider<WindowChrome>((ref) {
  final chrome = ChannelWindowChrome();
  ref.onDispose(chrome.dispose);
  return chrome;
});

final class ChannelWindowChrome implements WindowChrome {
  ChannelWindowChrome() {
    if (supported) _channel.setMethodCallHandler(_handle);
  }

  static const _channel = MethodChannel('noteduo/window');
  final _fullScreen = StreamController<bool>.broadcast();

  @override
  bool get supported => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  Future<Object?> _handle(MethodCall call) async {
    if (call.method == 'fullScreen') _fullScreen.add(call.arguments == true);
    return null;
  }

  @override
  Future<WindowButtons?> layout({required double height, required double centerY}) async {
    if (!supported) return null;
    try {
      final frame = await _channel.invokeMapMethod<String, Object?>('layout', {
        'height': height,
        'centerY': centerY,
      });
      if (frame == null) return null;
      return WindowButtons(
        start: (frame['start'] as num?)?.toDouble(),
        end: (frame['end'] as num?)?.toDouble(),
      );
    } on MissingPluginException {
      return null; // a runner without the channel keeps its title bar
    }
  }

  Future<void> _call(String method, [Object? argument]) async {
    try {
      await _channel.invokeMethod<void>(method, argument);
    } on MissingPluginException {
      // No runner support: nothing to move.
    }
  }

  @override
  Future<void> dark(bool dark) => _call('dark', dark);

  @override
  Future<void> drag() => _call('drag');

  @override
  Future<void> doubleClick() => _call('doubleClick');

  @override
  Future<void> minimize() => _call('minimize');

  @override
  Future<void> maximize() => _call('maximize');

  @override
  Future<void> close() => _call('close');

  @override
  Stream<bool> get fullScreen => _fullScreen.stream;

  void dispose() {
    if (supported) _channel.setMethodCallHandler(null);
    _fullScreen.close();
  }
}
