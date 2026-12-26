import 'package:flutter/widgets.dart';

/// A scroll view that keeps its offset while its route lives (a Settings page left and come back
/// to, a list switched away from), for every scroll view whose place is worth keeping, in place of
/// a `PageStorageKey` on it.
///
/// Flutter's `PageStorageKey` files a scroll view's offset under the keys above it, and every
/// scroll view inside it finds the same key above it: forui's tile groups and select menus,
/// a text field. Each then starts at the outer one's offset when it is built: past its own end
/// it springs back from its top (a page's groups when the page comes back, a menu as it
/// opens); in range it opens scrolled. [KeptScroll] keeps the offset in the route's page
/// storage under [id] alone, so the scroll views inside it keep nothing of it.
class KeptScroll extends StatelessWidget {
  const KeptScroll({super.key, required this.id, required this.builder});

  /// Names the offset in the route's storage: one per scroll view.
  final String id;

  /// The scroll view, its controller the one given.
  final Widget Function(BuildContext context, ScrollController controller) builder;

  @override
  Widget build(BuildContext context) => _Kept(key: ValueKey(('kept-scroll', id)), id: id, builder: builder);
}

class _Kept extends StatefulWidget {
  const _Kept({super.key, required this.id, required this.builder});

  final String id;
  final Widget Function(BuildContext context, ScrollController controller) builder;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  late final _controller = _KeptController(('kept-scroll', widget.id));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

class _KeptController extends ScrollController {
  _KeptController(this.id);

  final Object id;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _KeptPosition(
    id: id,
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

/// Saves and restores under [id], not under the keys above its scroll view.
class _KeptPosition extends ScrollPositionWithSingleContext {
  _KeptPosition({
    required this.id,
    required super.physics,
    required super.context,
    super.initialPixels,
    super.oldPosition,
    super.debugLabel,
  });

  final Object id;

  @override
  void saveScrollOffset() =>
      PageStorage.maybeOf(context.storageContext)?.writeState(context.storageContext, pixels, identifier: id);

  @override
  void restoreScrollOffset() {
    if (hasPixels) return;
    final kept = PageStorage.maybeOf(
      context.storageContext,
    )?.readState(context.storageContext, identifier: id);
    if (kept is double) correctPixels(kept);
  }
}
