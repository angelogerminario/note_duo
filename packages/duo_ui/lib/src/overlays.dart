import 'package:flutter/widgets.dart';

import 'floating_bars.dart';
import 'sheets.dart';

// The app's root layer above its Navigator: an `Overlay` of its own holding the [SheetLayer]
// (sheets and panels scale the app back behind them). Menus open in it, over everything (the note's
// toolbar on the keyboard, a sheet, a window), and keep clear of the [FloatingBars] it holds. Menus
// are in `menus.dart`, sheets and panels in `sheets.dart`, dialogs in `app_dialog.dart`, the quick
// switcher's and the palette's dialog in `command_dialog.dart`.

/// The app's builder: the root layer (see above).
Widget overlayRoot(BuildContext context, Widget? child) =>
    _OverlayRoot(child: SheetLayer(child: child ?? const SizedBox.shrink()));

/// The [SheetLayer] inside an `Overlay` of its own, above the Navigator: a text field in a
/// sheet finds an Overlay for its selection handles, and popovers opened from a sheet have
/// somewhere to go.
class _OverlayRoot extends StatefulWidget {
  const _OverlayRoot({required this.child});

  final Widget child;

  @override
  State<_OverlayRoot> createState() => _OverlayRootState();
}

class _OverlayRootState extends State<_OverlayRoot> {
  late final _entry = OverlayEntry(builder: (_) => widget.child);
  final _bars = FloatingBars();

  @override
  void didUpdateWidget(_OverlayRoot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child != widget.child) _entry.markNeedsBuild();
  }

  @override
  void dispose() {
    _entry
      ..remove()
      ..dispose();
    _bars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FloatingBarsScope(
    bars: _bars,
    child: Overlay(initialEntries: [_entry]),
  );
}
