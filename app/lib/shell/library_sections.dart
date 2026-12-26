import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/library/library.dart';
import '../git_ui/sync_status.dart';
import '../git_ui/vault_mood.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_menus.dart';

/// The open vault at the top of the sidebar, and of a phone's Home (its page is the sidebar's,
/// internal 1079): its button (a press opens the vault list), a git vault's sync state beside
/// it, then [trailing] (Home's Commands, Settings and tabs), a sync that needs the user under it.
class VaultHeader extends StatelessWidget {
  const VaultHeader({
    super.key,
    required this.session,
    this.trailing = const [],
    this.height,
    this.rowPadding = EdgeInsets.zero,
    this.rowsPadding = EdgeInsets.zero,
    this.buttonPadding,
  });

  final VaultSession session;
  final List<Widget> trailing;

  /// The row's least height (a phone's Home: the top band's, internal 1092).
  final double? height;

  /// Around the row (a phone's Home: the camera beside it, internal 1096).
  final EdgeInsets rowPadding;

  /// At the sides of the sync rows under it.
  final EdgeInsets rowsPadding;

  /// Inside the vault's button (a phone's Home, which lines its picture up with the page's edge);
  /// null: a button's own.
  final EdgeInsets? buttonPadding;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: rowPadding,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height ?? 0),
            child: Row(
              key: const Key('vault-row'),
              spacing: gap / 2,
              children: [
                Expanded(child: _VaultButton(session, padding: buttonPadding)),
                ...trailing,
              ],
            ),
          ),
        ),
        SyncAttentionRow(padding: rowsPadding.copyWith(top: gap)),
        SyncTransferRow(padding: rowsPadding.copyWith(top: gap)),
      ],
    );
  }
}

/// The open vault: its picture ([VaultPicture]), its name (body `lg` semibold) and the switch
/// chevrons; a press opens the vault list (no menu), where Add Vault is.
/// A git vault's picture is a button of its own, the sync's ([SyncStatusButton]).
class _VaultButton extends ConsumerWidget {
  const _VaultButton(this.session, {this.padding});

  final VaultSession session;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    final synced = ref.watch(syncStateProvider.select((s) => s.value != null));
    final mood = ref.watch(vaultMoodProvider);
    final styles = context.theme.buttonStyles.resolve({FButtonVariant.ghost, context.platformVariant});
    final own = styles.resolve({context.platformVariant}).contentStyle.padding;
    final padding = this.padding ?? own.resolve(TextDirection.ltr);
    // The room between the picture and the name, more where the cat can have its badge; two buttons
    // share it, a finger's more the cat's.
    final between = gap * (synced ? 2 : 1.5), cats = context.isTouch ? gap : between / 2;
    final picture = VaultPicture(
      session.record,
      key: const Key('vault-picture'),
      size: 28 * context.tokens.scaling,
      mood: mood?.cat ?? CatMood.calm,
    );
    final name = FButton(
      key: const Key('open-vaults'),
      variant: .ghost,
      style: .delta(
        contentStyle: .delta(
          padding: .value(synced ? padding.copyWith(left: between - cats) : padding),
          spacing: between,
        ),
      ),
      mainAxisAlignment: .start,
      prefix: synced ? null : Semantics(label: mood?.words, child: picture),
      suffix: const Icon(FLucideIcons.chevronsUpDown),
      onPress: () => openVaultsPanel(context),
      child: Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              session.record.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.lg.semiBold,
            ),
            if (session.readOnly) Text('Read-only', style: context.text.mutedXs),
          ],
        ),
      ),
    );
    if (!synced) return name;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SyncStatusButton(
            padding: padding.copyWith(right: cats),
            child: picture,
          ),
          Expanded(child: name),
        ],
      ),
    );
  }
}

/// The library's sections, one sliver: Pinned (once something is pinned), Files (the tree, then the Trash in
/// a writable vault) and Tags (when the notes have some), in the sidebar under its rows and on a phone's Home
/// under Recent (internal 1079). They fold from their titles, kept folded on this device
/// ([foldedSectionsPreference]): the same in both places.
class NotesLibrarySections extends ConsumerWidget {
  const NotesLibrarySections({
    super.key,
    required this.canWrite,
    required this.destination,
    this.covered = 0,
    this.band,
    this.onHome = false,
  });

  final bool canWrite;

  /// A phone's Home: no + on Files (Home has one beside the bar of screens), each section in a rounded group
  /// ([PageGroups]).
  final bool onHome;

  /// The active tab's page, marked in the list.
  final Destination destination;

  /// How much of the list's bottom the bar of screens covers ([FileTreeSliver.covered]).
  final double covered;

  /// Where the tree keeps the open folder's row ([FileTreeSliver.band]).
  final StuckBand? band;

  static const _pinned = 'pinned', _files = 'files', _tags = 'tags';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pinCount = ref.watch(pinsProvider.select((p) => p.value?.items.length ?? 0));
    final tags = ref.watch(tagTreeProvider).value ?? const [];
    bool open(String section) =>
        ref.watch(foldedSectionsPreference.provider.select((folded) => !folded.contains(section)));
    final pinnedOpen = open(_pinned), filesOpen = open(_files), tagsOpen = open(_tags);
    void toggle(String section) =>
        unawaited(ref.read(devicePreferencesProvider.notifier).toggleFold(section));
    return SliverMainAxisGroup(
      slivers: [
        if (pinCount > 0)
          SidebarSection(
            grouped: onHome,
            header: SidebarHeader(
              key: const Key('sidebar-pinned'),
              label: 'Pinned',
              open: pinnedOpen,
              onToggle: () => toggle(_pinned),
            ),
            sliver: PinnedSliver(selected: destination.path, folded: !pinnedOpen, grouped: onHome),
          ),
        SidebarSection(
          grouped: onHome,
          header: FilesHeader(open: filesOpen, onToggle: () => toggle(_files), makes: !onHome),
          sliver: SliverMainAxisGroup(
            slivers: [
              FileTreeSliver(
                selected: destination.path,
                folded: !filesOpen,
                grouped: onHome,
                covered: covered,
                band: band,
              ),
              if (canWrite)
                TrashRowSliver(selected: destination is TrashDestination, folded: !filesOpen, ruled: onHome),
            ],
          ),
        ),
        if (tags.isNotEmpty)
          SidebarSection(
            grouped: onHome,
            header: SidebarHeader(
              key: const Key('sidebar-tags'),
              label: 'Tags',
              open: tagsOpen,
              onToggle: () => toggle(_tags),
            ),
            sliver: TagsSliver(tags: tags, selected: destination, folded: !tagsOpen, grouped: onHome),
          ),
      ],
    );
  }
}
