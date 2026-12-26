import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FBuildContext;

/// Which end of the window's top the window's own buttons sit at: the Mac's traffic lights
/// at the leading one (over the sidebar), Windows' and Linux's buttons at the trailing one.
enum CaptionSide { leading, trailing }

/// The desktop window's title bar folded into the app's top band (internal DESIGN §9, Window
/// chrome): the band is the tab row (the strip of small buttons at the page's top), and the
/// window's buttons sit in it, centred on the tabs. Null (no [WindowCaptionScope] above: not a
/// desktop, a runner that keeps its title bar, full screen): the window has its own bar.
@immutable
final class WindowCaption {
  const WindowCaption({required this.side, required this.extent, required this.height});

  final CaptionSide side;

  /// How far the buttons reach from the window's edge on [side], with a gap after them.
  final double extent;

  /// The band's height: the tab row's bottom.
  final double height;

  static WindowCaption? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WindowCaptionScope>()?.caption;

  /// The tab row's height for [context]'s theme: a small forui button and a margin.
  static double tabRowOf(BuildContext context) => context.theme.style.sizes.field.sm + 8;

  /// The band for [context]'s theme: the tab row, the buttons centred on the tabs.
  static ({double height, double centerY}) bandOf(BuildContext context) {
    final bar = tabRowOf(context);
    return (height: bar, centerY: bar / 2);
  }

  @override
  bool operator ==(Object other) =>
      other is WindowCaption && other.side == side && other.extent == extent && other.height == height;

  @override
  int get hashCode => Object.hash(side, extent, height);
}

/// How much of the page's top band the window's buttons take, from each end of the page
/// (the shell gives it: room only where the page meets the window's edge, e.g. the Mac's
/// leading end once the sidebar is folded away). The tab strip keeps its tabs clear of it.
class CaptionRoom extends InheritedWidget {
  const CaptionRoom({super.key, this.leading = 0, this.trailing = 0, required super.child});

  final double leading;
  final double trailing;

  static CaptionRoom? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CaptionRoom>();

  @override
  bool updateShouldNotify(CaptionRoom oldWidget) =>
      oldWidget.leading != leading || oldWidget.trailing != trailing;
}

/// Where the app's host of the window's title bar puts [caption] for the widgets under it
/// ([WindowCaption.maybeOf]); null where the window has its own bar.
class WindowCaptionScope extends InheritedWidget {
  const WindowCaptionScope({super.key, required this.caption, required super.child});

  final WindowCaption? caption;

  @override
  bool updateShouldNotify(WindowCaptionScope oldWidget) => oldWidget.caption != caption;
}
