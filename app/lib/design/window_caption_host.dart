import 'dart:async';
import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/window_chrome.dart';
import 'caption_buttons.dart';
import 'window_drag.dart';

/// The app builder's layer on a desktop: asks the runner to fold its title bar
/// into the band ([WindowChrome.layout]); once it has, every screen gets the band as top
/// padding (an `AppBar`'s background reaches into it, its content stays below), the band
/// moves and zooms the window ([WindowDragArea]), and where the app draws the window's
/// buttons (Windows, Linux) they sit at its trailing end ([CaptionButtons]). The workspace
/// takes the band back for its tab row ([WindowCaption.maybeOf], [CaptionRoom]).
class WindowCaptionHost extends ConsumerStatefulWidget {
  const WindowCaptionHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WindowCaptionHost> createState() => _WindowCaptionHostState();
}

class _WindowCaptionHostState extends ConsumerState<WindowCaptionHost> {
  StreamSubscription<bool>? _fullScreen;
  bool _isFullScreen = false;

  /// The app under it moves as the band comes and goes (at the start, in full screen) and isn't
  /// built anew (internal 1979).
  final _app = GlobalKey();
  ({double height, double centerY})? _asked;
  WindowButtons? _buttons;

  /// The window said it keeps its title bar; and whether that was last told to be dark.
  bool _keepsBar = false;
  bool? _dark;

  @override
  void initState() {
    super.initState();
    final chrome = ref.read(windowChromeProvider);
    if (chrome.supported) {
      _fullScreen = chrome.fullScreen.listen((on) {
        if (mounted) setState(() => _isFullScreen = on);
      });
    }
  }

  @override
  void dispose() {
    _fullScreen?.cancel();
    super.dispose();
  }

  void _layOut(WindowChrome chrome, ({double height, double centerY}) band) {
    _asked = band;
    chrome.layout(height: band.height, centerY: band.centerY).then((buttons) {
      if (mounted && _asked == band) {
        setState(() {
          _buttons = buttons;
          _keepsBar = buttons == null;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final chrome = ref.watch(windowChromeProvider);
    final app = KeyedSubtree(key: _app, child: widget.child);
    if (!chrome.supported) return app;
    final band = WindowCaption.bandOf(context);
    if (band != _asked) _layOut(chrome, band);
    final dark = context.theme.colors.brightness == Brightness.dark;
    if (_keepsBar && dark != _dark) unawaited(chrome.dark(_dark = dark));
    final buttons = _buttons;
    if (buttons == null || _isFullScreen) return WindowCaptionScope(caption: null, child: app);

    // The runner places its own buttons (the Mac's) and says where; otherwise the app draws them.
    final native = buttons.end;
    final gap = context.tokens.gap;
    final caption = native != null
        ? WindowCaption(side: CaptionSide.leading, extent: native + gap, height: band.height)
        : WindowCaption(
            side: defaultTargetPlatform == TargetPlatform.macOS ? CaptionSide.leading : CaptionSide.trailing,
            extent: CaptionButtons.widthOf(context) + gap,
            height: band.height,
          );
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, band.height);
    return WindowCaptionScope(
      caption: caption,
      child: WindowDragArea(
        band: band.height,
        child: Stack(
          alignment: Alignment.topLeft,
          fit: StackFit.passthrough,
          children: [
            MediaQuery(
              data: media.copyWith(
                padding: media.padding.copyWith(top: top),
                viewPadding: media.viewPadding.copyWith(top: math.max(media.viewPadding.top, top)),
              ),
              child: app,
            ),
            if (native == null)
              Positioned(
                top: 0,
                left: caption.side == CaptionSide.leading ? 0 : null,
                right: caption.side == CaptionSide.trailing ? 0 : null,
                child: CaptionButtons(height: band.height),
              ),
          ],
        ),
      ),
    );
  }
}
