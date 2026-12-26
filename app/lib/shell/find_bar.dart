import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';
import 'find_typing.dart';

/// Find in the page on a phone: the toolbars' box floating at the bottom, on the keyboard while it is
/// up: the field, "2 of 7", ⌃ and ⌄ for the previous and the next match, and ×. A page's own bar there
/// (the note's toolbar) goes under it. With room, find is the side panel's (`FindPanel`).
class FindBar extends StatefulWidget {
  const FindBar({super.key, required this.find});

  final PageFind find;

  static const height = 44 + 2 * ToolbarMetrics.inset;

  /// The bar's bottom, from the screen's: on the keyboard, or where the phone's bars float.
  static double bottomOf(BuildContext context) => math.max(
    PhoneToolbarPlace.lowInset(context),
    MediaQuery.viewInsetsOf(context).bottom + context.tokens.gap,
  );

  @override
  State<FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<FindBar> with FindTyping {
  FloatingBars? _bars;

  @override
  PageFind get find => widget.find;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bars = FloatingBars.of(context);
    if (bars == _bars) return;
    _bars?.removeListener(_barsMoved);
    _bars = bars?..addListener(_barsMoved);
  }

  @override
  void dispose() {
    _bars?.removeListener(_barsMoved);
    super.dispose();
  }

  void _barsMoved() {
    if (mounted) setState(() {});
  }

  /// Over the page's own bar at the bottom, if one is there.
  double _bottom(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height, gap = context.tokens.gap;
    var bottom = FindBar.bottomOf(context);
    for (final box in _bars?.boxes ?? const <Rect>[]) {
      if (box.top > height / 4) bottom = math.max(bottom, height - box.top + gap);
    }
    return bottom;
  }

  @override
  Widget build(BuildContext context) {
    final side = MediaQuery.paddingOf(context);
    return Positioned(
      left: PhoneBar.margin + side.left,
      right: PhoneBar.margin + side.right,
      bottom: _bottom(context),
      height: FindBar.height,
      child: ListenableBuilder(
        listenable: find,
        builder: (context, _) => Appear(
          visible: find.isOpen,
          child: ToolbarPill(key: const Key('page-find'), child: findKeys(_row(context))),
        ),
      ),
    );
  }

  Widget _row(BuildContext context) {
    final count = switch ((find.query.trim().isEmpty, find.count)) {
      (true, _) => '',
      (false, 0) => 'No results',
      (false, final n) => '${find.current + 1} of $n',
    };
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Row(
        children: [
          Icon(AppIcons.search, size: 18, color: context.theme.colors.mutedForeground),
          const SizedBox(width: 10),
          Expanded(child: findField(bare: true)),
          Text(count, key: const Key('page-find-count'), style: context.text.mutedSm),
          const SizedBox(width: 4),
          ChromeButton(
            key: const Key('page-find-previous'),
            icon: FLucideIcons.chevronUp,
            semanticsLabel: 'Previous Match',
            size: FindBar.height - 2 * ToolbarMetrics.inset,
            onPress: find.count == 0 ? null : find.previous,
          ),
          ChromeButton(
            key: const Key('page-find-next'),
            icon: FLucideIcons.chevronDown,
            semanticsLabel: 'Next Match',
            size: FindBar.height - 2 * ToolbarMetrics.inset,
            onPress: find.count == 0 ? null : find.next,
          ),
          ChromeButton(
            key: const Key('page-find-done'),
            icon: AppIcons.close,
            semanticsLabel: 'Close Find',
            size: FindBar.height - 2 * ToolbarMetrics.inset,
            onPress: closeFind,
          ),
        ],
      ),
    );
  }
}

/// The page with room for [find]'s bar at its bottom while it is open: a match shown, a list's end and
/// a canvas's toolbar keep over it, as they keep over the keyboard and the home indicator.
class FindRoom extends StatelessWidget {
  const FindRoom({super.key, required this.find, required this.child});

  /// Null on a page without find.
  final PageFind? find;
  final Widget child;

  // Always the same tree: the page keeps its state as the room comes and goes.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: find ?? const AlwaysStoppedAnimation<double>(0),
    builder: (context, _) {
      final media = MediaQuery.of(context);
      if (!(find?.isOpen ?? false)) return MediaQuery(data: media, child: child);
      final cover = FindBar.bottomOf(context) + FindBar.height + context.tokens.gap;
      return MediaQuery(
        data: media.copyWith(
          // A canvas's toolbar dips into the safe area: not into the bar.
          padding: media.viewInsets.bottom > 0
              ? null
              : media.padding.copyWith(bottom: cover + PhoneToolbarPlace.dip),
          viewInsets: media.viewInsets.copyWith(bottom: cover),
        ),
        child: child,
      );
    },
  );
}
