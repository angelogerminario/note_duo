import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'dimmed_routes.dart';
import 'floating_window.dart' show showFloatingWindow;
import 'grabber.dart';
import 'panel_header.dart' show SheetHeader;
import 'panel_title.dart' show PanelScope, PanelTitle;
import 'tokens.dart' show Breakpoints, DuoTokensContext;

// Sheets and panels (internal FORUI F3): forui's modal sheet from the bottom, over the dimmed app.
// [SheetLayer] puts the app's Navigator in a route of a Navigator of its own; sheets open on that
// one, above everything of the app's. On a big screen a panel is a window in the middle of it
// instead (no sheet from the side).

/// Where sheets open: the app's Navigator as the first route of a Navigator of its own. Put around the app's Navigator (`WidgetsApp.builder`'s child).
class SheetLayer extends StatefulWidget {
  const SheetLayer({super.key, required this.child});

  final Widget child;

  @override
  State<SheetLayer> createState() => _SheetLayerState();
}

class _SheetLayerState extends State<SheetLayer> {
  late final _child = ValueNotifier<Widget>(widget.child);
  late final Route<void> _base = PageRouteBuilder<void>(
    settings: const RouteSettings(name: 'app'),
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, _, _) =>
        ValueListenableBuilder<Widget>(valueListenable: _child, builder: (_, app, _) => app),
  );

  @override
  void didUpdateWidget(SheetLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _child.value = widget.child;
  }

  @override
  void dispose() {
    _child.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Navigator(onGenerateRoute: (_) => _base);
}

/// A sheet of the app's from the bottom, over everything.
/// With a [title] it is a panel's ([PanelScope]): its top row has the title of the page in
/// front and a round × ([SheetHeader]); without (a menu), a grabber. Close it with
/// `Navigator.of(context).pop()` from inside. [around] goes round the whole sheet, its grabber
/// too; [tall] lets it reach the status bar.
///
/// Without [dims] the app behind stays as it is (a look being tried on it).
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? title,
  bool dims = true,
  Widget Function(Widget sheet)? around,
  bool tall = false,
}) {
  final media = MediaQuery.of(context);
  return showDimmedSheet<T>(
    context: context,
    dims: dims,
    constraints: BoxConstraints(maxHeight: media.size.height - media.padding.top - (tall ? 0 : 24)),
    builder: (context) {
      final sheet = _SheetSurface(child: Builder(builder: builder));
      final whole = around?.call(sheet) ?? sheet;
      return title == null ? whole : PanelScope(title: title, child: whole);
    },
  );
}

/// A sheet's background: rounded at the top, a panel's header or a grabber at the top. Its
/// content keeps clear of the home indicator; the sheet itself stops at the sides' safe area
/// ([showAppSheet]), short of the folded Duo's strip.
class _SheetSurface extends StatelessWidget {
  const _SheetSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final colors = theme.colors;
    final side = BorderSide(color: colors.border);
    final radius = theme.style.borderRadius.xl.topLeft;
    return DecoratedBox(
      key: const Key('app-sheet'),
      decoration: BoxDecoration(
        color: context.tokens.ui.popover,
        border: Border(top: side),
        borderRadius: BorderRadius.vertical(top: radius),
      ),
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (PanelScope.maybeOf(context) case final headings?)
              SheetHeader(headings: headings)
            else
              const Center(
                child: Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Grabber(key: Key('sheet-grabber')),
                ),
              ),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

/// A panel's window on a big screen (scaled: 1.25 on iOS), as tall as its content up to this.
const kPanelWindowSize = Size(520, 640);

/// A panel of the app's own (the vault list, the sync panel, Move To): a sheet from the bottom on a
/// phone; on a big screen (an iPad, the Mac, the Duo open) a window in the middle of the screen.
/// Its header (the sheet's top row, the window's title bar) has [title] until its page gives its
/// own ([PanelTitle]). Close it with `Navigator.of(context).pop()` from inside. The window is
/// [size] at most ([kPanelWindowSize] by default), as tall as its content up to that.
Future<T?> openPanel<T>(
  BuildContext context,
  WidgetBuilder builder, {
  required String title,
  Size size = kPanelWindowSize,
}) {
  if (Breakpoints.isCompact(MediaQuery.sizeOf(context).width)) {
    return showAppSheet<T>(context: context, title: title, builder: builder);
  }
  return showFloatingWindow<T>(
    context: context,
    title: title,
    size: size,
    hug: true,
    around: (window) => PanelScope(title: title, child: window),
    builder: builder,
  );
}

/// [openPanel] in the app's panel frame: padded, scrolling when taller than the room. [builder]
/// gets the function that closes it (the vault list after a switch, Settings before it opens
/// something else); a page's [PanelTitle] given it as its back shows no back (the header's ×
/// closes it).
Future<T?> openScrollingPanel<T>(
  BuildContext context,
  Widget Function(VoidCallback close) builder, {
  required String title,
  Size size = kPanelWindowSize,
}) {
  final pad = context.tokens.padding;
  return openPanel<T>(context, title: title, size: size, (panel) {
    final close = PanelScope.maybeOf(panel)?.close ?? () => Navigator.of(panel).pop();
    return SingleChildScrollView(padding: EdgeInsets.all(pad), child: builder(close));
  });
}
