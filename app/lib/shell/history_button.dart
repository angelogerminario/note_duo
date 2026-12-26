import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';
import 'destination_icon.dart';

/// Back or forward in [tab]'s history: a tap goes one page; a long press or a right click lists the
/// pages that way, nearest first, and picking one goes straight there. Disabled when there is
/// nothing that way. A [phone]'s back goes where the page was opened from, and lists the pages
/// opened one from another (internal 1218).
class HistoryButton extends ConsumerWidget {
  const HistoryButton({
    super.key,
    required this.tab,
    required this.forward,
    this.phone = false,
    this.large = false,
    this.size,
  });

  final WorkspaceTab tab;
  final bool forward;
  final bool phone;

  /// The phone bar's size ([ChromeButton.large]).
  final bool large;

  /// A phone's top band's size ([ChromeButton.size]).
  final double? size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages = forward
        ? tab.forwardList
        : phone
        ? tab.chainBack
        : tab.backList;
    void go(int steps) {
      // A phone's ‹: a step back inside the page first (internal 1384).
      if (phone && !forward && steps == 1 && ref.read(pageBackProvider(tab.current.id)).back()) return;
      final workspace = ref.read(workspaceProvider.notifier);
      if (forward) {
        workspace.goForward(steps, tab.id);
      } else {
        workspace.goBack(steps, tab.id);
      }
    }

    void menu(BuildContext context) => showMenuOverlay(
      context: context,
      key: Key(forward ? 'forward-menu' : 'back-menu'),
      menu: [
        FItemGroup(
          children: [
            for (final (i, entry) in pages.indexed)
              MenuAction(
                icon: destinationIcon(context, entry.destination),
                title: entry.destination.title,
                onPress: () => go(i + 1),
              ),
          ],
        ),
      ],
    );

    // A phone's page from one in another tab has none listed here, and still goes back.
    final enabled = pages.isNotEmpty || (phone && !forward && tab.current.from != null);
    final listed = pages.isNotEmpty;
    return Builder(
      builder: (context) => ChromeButton(
        key: Key(forward ? 'tab-forward' : 'tab-back'),
        icon: forward ? FLucideIcons.chevronRight : FLucideIcons.chevronLeft,
        onPress: enabled ? () => go(1) : null,
        onLongPress: listed ? () => menu(context) : null,
        onSecondaryPress: listed ? () => menu(context) : null,
        semanticsLabel: forward ? 'Forward' : 'Back',
        large: large,
        size: size,
      ),
    );
  }
}
