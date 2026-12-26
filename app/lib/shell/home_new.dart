import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../features/home/new_kinds.dart';
import '../features/library/library.dart';
import '../features/search/search.dart';
import '../services/services.dart';

/// What Home makes, at the top of [session]'s vault; null in one that can't be written.
HomeActions? homeActions(BuildContext context, WidgetRef ref, VaultSession session) => session.readOnly
    ? null
    : (
        newNote: () => newNote(context, ref),
        newCanvas: () => newCanvas(context, ref),
        newPaper: () => newCanvas(context, ref, paper: true),
        newOfKind: (kind) => newOfKind(context, ref, kind),
        newFolder: () => newFolder(context, ref, VaultPath.root),
      );

/// Home's + on a phone, beside the bar of screens under the right thumb: a menu of what it makes
/// ([newKinds]) or brings in ([addFilesGroup]) grows out of it over the dimmed page, the + a ×
/// meanwhile. [open] says so (the shell dims the page under the bar: [HomeDim]).
class HomeNewButton extends ConsumerWidget {
  const HomeNewButton({super.key, required this.session, required this.open});

  final VaultSession session;
  final ValueNotifier<bool> open;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ValueListenableBuilder(
    valueListenable: open,
    builder: (context, shown, _) => PhoneNavButton(
      key: const Key('home-new'),
      icon: AppIcons.add,
      label: shown ? 'Close' : 'New',
      primary: true,
      turned: shown,
      onPress: () => unawaited(_menu(context, ref)),
    ),
  );

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final actions = homeActions(context, ref, session);
    if (actions == null || open.value) return;
    final accent = context.theme.colors.primary;
    // The dim goes as a kind is picked, not once the menu has shrunk away.
    void pick(VoidCallback make) {
      open.value = false;
      make();
    }

    open.value = true;
    await showMenuOverlay(
      context: context,
      key: const Key('home-new-menu'),
      menu: [
        FItemGroup(
          children: [
            for (final k in newKinds(actions))
              MenuAction(
                key: Key('home-new-${k.kind.name}'),
                leading: Icon(k.icon, color: accent),
                title: k.label,
                onPress: () => pick(k.make),
              ),
          ],
        ),
        // A phone's Files has no + of its own.
        addFilesGroup(context, ref, VaultPath.root),
      ],
    );
    open.value = false;
  }
}

/// The shape of a phone's search field, over Home ([HomeSearch]), around the [field] typed in: its
/// icon and words over those of the rows under it.
class HomeSearchFrame extends StatelessWidget {
  const HomeSearchFrame({super.key, required this.field});

  final Widget field;

  @override
  Widget build(BuildContext context) {
    final rows = pageRowPlaces(context, context.tokens.padding);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: PageGroups.fill(context),
        borderRadius: .all(context.tokens.capsule(44)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: rows.start),
          child: Row(
            spacing: SearchBox.iconGap(rows.spacing),
            children: [
              Icon(AppIcons.search, size: rows.icon, color: context.theme.colors.mutedForeground),
              Expanded(child: field),
            ],
          ),
        ),
      ),
    );
  }
}

/// The page's dim while Home's + is [open], under the bar and its buttons.
class HomeDim extends StatelessWidget {
  const HomeDim({super.key, required this.open});

  final ValueNotifier<bool> open;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder(
      valueListenable: open,
      builder: (context, shown, _) => AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: Motion.appearTouch,
        child: ColoredBox(color: context.tokens.drawerScrim, child: const SizedBox.expand()),
      ),
    ),
  );
}
