import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'conflict_resolver.dart';
import 'encryption_page.dart';
import 'git_account_page.dart';
import 'git_options_page.dart';
import 'recently_deleted.dart';
import 'sync_card.dart';
import 'sync_lists.dart';
import 'sync_words.dart';
import 'unlock_vault.dart';

/// The sync panel of the open git vault, from the status button or the attention row.
void openSyncPanel(BuildContext context) =>
    unawaited(openScrollingPanel<void>(context, title: 'Sync', (close) => SyncPanel(onClose: close)));

enum _Page { overview, uploads, history, deleted, account, token, signIn, encryption, options, unlock }

/// How the sync is: the state, or the problem and its way out, in one card ([SyncCard]), conflicts
/// and recent events; then pages: Not Uploaded Yet, History (Recently Deleted in it), and the vault's
/// Account, Encryption and Options. Also Settings' Sync page, with [onBack].
class SyncPanel extends StatefulWidget {
  const SyncPanel({super.key, this.onClose, this.onBack});

  final VoidCallback? onClose;

  /// The first page's way back (Settings' list); none in the panel.
  final VoidCallback? onBack;

  @override
  State<SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends State<SyncPanel> {
  var _page = _Page.overview;

  void _open(_Page page) => setState(() => _page = page);

  void _overview() => _open(_Page.overview);

  @override
  Widget build(BuildContext context) {
    final page = switch (_page) {
      _Page.uploads => SyncUploadsPage(onBack: _overview),
      _Page.history => SyncHistoryPage(onBack: _overview, onDeleted: () => _open(_Page.deleted)),
      _Page.deleted => RecentlyDeleted(onBack: () => _open(_Page.history)),
      _Page.account => GitAccountPage(onBack: _overview),
      _Page.token => GitAccountPage(onBack: _overview, step: GitAccountStep.token),
      _Page.signIn => GitAccountPage(onBack: _overview, step: GitAccountStep.signIn),
      _Page.encryption => EncryptionPage(onBack: _overview),
      _Page.options => GitOptionsPage(
        onBack: _overview,
        onStopped: widget.onClose ?? widget.onBack ?? _overview,
      ),
      _Page.unlock => UnlockVault(onBack: _overview, onUnlocked: _overview),
      _Page.overview => _SyncOverview(onBack: widget.onBack, open: _open),
    };
    return LightMorphPages(
      child: KeyedSubtree(key: ValueKey(_page), child: page),
    );
  }
}

class _SyncOverview extends ConsumerWidget {
  const _SyncOverview({required this.onBack, required this.open});

  final VoidCallback? onBack;
  final ValueChanged<_Page> open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(vaultSyncProvider);
    final s = ref.watch(syncStateProvider).value;
    final gap = context.tokens.gap;
    if (sync == null || s == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          PanelTitle('Sync', onBack: onBack),
          Text('This vault isn’t synced with git', style: context.text.mutedSm),
        ],
      );
    }
    final account = ref.watch(gitAccountsProvider).value?.account(s.settings.accountId);
    final waiting = waitingCount(s);
    return Column(
      key: const Key('sync-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 2,
      children: [
        PanelTitle('Sync', onBack: onBack),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            SyncCard(
              state: s,
              sync: sync,
              onFix: (fix) => open(switch (fix) {
                SyncFix.account => _Page.account,
                SyncFix.token => _Page.token,
                SyncFix.signIn => _Page.signIn,
                SyncFix.unlock => _Page.unlock,
              }),
            ),
            Text(remoteLabel(s.settings), textAlign: TextAlign.center, style: context.text.mutedSm),
          ],
        ),
        if (s.conflicts.isNotEmpty)
          SettingsSection(
            title: 'Conflicts',
            children: [
              for (final c in s.conflicts)
                SettingsLink(
                  key: Key('sync-conflict-${c.notePath}'),
                  icon: FLucideIcons.fileWarning,
                  title: noteName(c.notePath),
                  detail: 'Changed here and on ${c.device}',
                  onPressed: () => openConflict(context, c),
                ),
            ],
          ),
        if (s.notices.isNotEmpty) _Notices(state: s, sync: sync),
        if (s.tooBig.isNotEmpty)
          SettingsSection(
            key: const Key('sync-too-big'),
            title: 'Too Big to Upload',
            footer:
                'GitHub’s limit is 100 MB per file. These files stay only on this device. Everything '
                'else syncs.',
            children: [
              for (final path in s.tooBig.take(20)) SettingsText(icon: FLucideIcons.fileX, text: path),
              if (s.tooBig.length > 20) SettingsText(text: '${s.tooBig.length - 20} more'),
            ],
          ),
        if (s.leftOut.isNotEmpty)
          SettingsSection(
            key: const Key('sync-left-out'),
            title: 'Not on This Device',
            footer:
                'This device can’t store files with these names. They’re safe in the repository. Rename '
                'them on another device to get them here.',
            children: [
              for (final path in s.leftOut.take(20)) SettingsText(icon: FLucideIcons.fileX, text: path),
              if (s.leftOut.length > 20) SettingsText(text: '${s.leftOut.length - 20} more'),
            ],
          ),
        SettingsSection(
          children: [
            SettingsLink(
              key: const Key('sync-uploads'),
              icon: FLucideIcons.upload,
              title: 'Not Uploaded Yet',
              value: waiting == 0 ? 'None' : '$waiting',
              onPressed: () => open(_Page.uploads),
            ),
            SettingsLink(
              key: const Key('sync-history'),
              icon: AppIcons.history,
              title: 'History',
              onPressed: () => open(_Page.history),
            ),
          ],
        ),
        SettingsSection(
          title: 'This Vault',
          children: [
            SettingsLink(
              key: const Key('sync-account'),
              icon: FLucideIcons.user,
              title: 'Account',
              value: account == null ? 'None' : account.login ?? account.username,
              onPressed: () => open(_Page.account),
            ),
            SettingsLink(
              key: const Key('sync-encryption'),
              icon: AppIcons.encrypted,
              title: 'Encryption',
              value: switch (encryptionStatusOf(s)) {
                EncryptionStatus.off => 'Off',
                EncryptionStatus.on => 'On',
                EncryptionStatus.locked => 'Locked',
              },
              onPressed: () => open(_Page.encryption),
            ),
            SettingsLink(
              key: const Key('sync-options'),
              icon: AppIcons.options,
              title: 'Options',
              onPressed: () => open(_Page.options),
            ),
          ],
        ),
      ],
    );
  }
}

/// What the sync did on its own (a note kept, a copy made), each dismissed or all cleared.
class _Notices extends StatelessWidget {
  const _Notices({required this.state, required this.sync});

  final SyncState state;
  final VaultSync sync;

  @override
  Widget build(BuildContext context) => SettingsSection(
    title: 'Recent Events',
    action: FButton(
      key: const Key('sync-notices-clear'),
      variant: .ghost,
      size: .xs,
      mainAxisSize: .min,
      onPress: sync.dismissAllNotices,
      child: const Text('Clear'),
    ),
    children: [
      for (final n in state.notices)
        SettingsText(
          key: Key('sync-notice-${n.id}'),
          icon: syncNoticeIcon(n),
          text: syncNoticeText(n),
          trailing: toolbarTip('Dismiss', FButton.icon(
            key: Key('sync-notice-dismiss-${n.id}'),
            variant: .ghost,
            size: .xs,
            semanticsLabel: 'Dismiss',
            onPress: () => sync.dismissNotice(n.id),
            child: const Icon(AppIcons.close),
          )),
        ),
    ],
  );
}
