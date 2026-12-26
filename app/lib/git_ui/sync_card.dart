import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'git_words.dart';
import 'sync_words.dart';
import 'transfer_progress.dart';

/// What the sync card's button opens.
enum SyncFix { account, token, signIn, unlock }

/// How the sync is, said once in one card: the state (or the problem) with its icon, when it last
/// synced and what waits, and Sync Now; with a problem also why, and the ways out side by side, each button named
/// after what it does: a page of the panel ([onFix]) or an action here, then Try Again. A problem
/// only the user can fix tints the card. A rewritten history keeps its two ways, a reset confirmed
/// in place. An action's error shows here: a dialog can't open from a panel.
class SyncCard extends ConsumerStatefulWidget {
  const SyncCard({super.key, required this.state, required this.sync, required this.onFix});

  final SyncState state;
  final VaultSync sync;
  final ValueChanged<SyncFix> onFix;

  @override
  ConsumerState<SyncCard> createState() => _SyncCardState();
}

class _SyncCardState extends ConsumerState<SyncCard> {
  String? _error;

  Future<void> _run(Future<void> Function() work) async {
    setState(() => _error = null);
    try {
      await work();
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeGitError(e));
    }
  }

  Future<void> _reset() async {
    if (await askReset(context, id: 'sync-reset') && mounted) await _run(widget.sync.resetToRemote);
  }

  void _syncNow() => unawaited(widget.sync.syncNow().catchError((Object _) {}));

  @override
  Widget build(BuildContext context) {
    final s = widget.state, problem = s.problem, now = DateTime.now();
    final colors = context.theme.colors, gap = context.tokens.gap;
    final accounts = ref.watch(gitAccountsProvider).value;
    final account = accounts?.account(s.settings.accountId);
    final signedIn = account?.oauth ?? false;
    final serious = problem != null && !problem.isTemporary;
    final app = ref.watch(gitHubAppProvider);
    final reason = switch (problem) {
      null => null,
      _ => syncProblemExplanation(problem, signedIn: signedIn, gitHubApp: app.installPage != null),
    };
    final title = switch (problem) {
      null => syncStatusLine(s, now, amount: false),
      _ => syncProblemTitle(problem, now, signedIn: signedIn),
    };
    final muted = context.text.mutedSm;
    return Container(
      key: const Key('sync-card'),
      padding: EdgeInsets.all(gap * 2),
      decoration: BoxDecoration(
        color: serious ? context.tokens.wash(colors.destructive) : colors.card,
        borderRadius: context.theme.style.borderRadius.lg,
        border: Border.all(color: serious ? colors.destructive.withValues(alpha: 0.25) : colors.border),
      ),
      child: Column(
        key: problem == null ? null : const Key('sync-problem'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 1.5,
        children: [
          Row(
            spacing: gap * 1.5,
            children: [
              Icon(
                _icon(s),
                size: 24 * context.tokens.scaling,
                color: serious || syncNeedsAttention(s) ? colors.destructive : colors.foreground,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      key: const Key('sync-status-line'),
                      // One line while it works: the panel stays still.
                      maxLines: problem == null && s.phase.isBusy ? 1 : null,
                      overflow: problem == null && s.phase.isBusy ? TextOverflow.ellipsis : null,
                      style: context.text.md.semiBold,
                    ),
                    // One line, whatever it holds: nothing under it moves when a sync starts or ends.
                    Stack(
                      alignment: AlignmentDirectional.centerStart,
                      children: [
                        Visibility.maintain(
                          visible: !s.phase.isBusy,
                          child: Text(_since(s, now), style: muted),
                        ),
                        if (s.phase.isBusy) _Transfer(s.progress),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (reason != null) Text(reason, style: context.text.sm.copyWith(height: 1.45)),
          if (_error case final error?)
            Text(
              error,
              key: const Key('sync-action-error'),
              style: context.text.sm.semiBold.copyWith(color: colors.destructive, height: 1.4),
            ),
          _Actions([
            if (problem != null)
              ..._fixes(problem, account, hasAccounts: accounts?.accounts.isNotEmpty ?? false),
            (problem == null ? 'Sync Now' : 'Try Again', (label) => _syncButton(s, label)),
          ]),
        ],
      ),
    );
  }

  Widget _syncButton(SyncState s, String label) => FButton(
    key: const Key('git-sync-now'),
    variant: .outline,
    prefix: widget.state.problem == null ? const Icon(AppIcons.sync) : null,
    onPress: s.phase.isBusy ? null : _syncNow,
    child: Text(label),
  );

  /// The ways out of [problem], the likeliest first and filled.
  List<(String, Widget Function(String label))> _fixes(
    SyncProblem problem,
    GitAccount? account, {
    required bool hasAccounts,
  }) {
    final sync = widget.sync, signedIn = account?.oauth ?? false;
    (String, Widget Function(String)) fix(
      String key,
      String label,
      VoidCallback onPress, {
      FButtonVariant variant = .primary,
    }) => (label, (label) => FButton(key: Key(key), variant: variant, onPress: onPress, child: Text(label)));
    (String, Widget Function(String)) open(String label, SyncFix to, [String key = 'sync-open-account']) =>
        fix(key, label, () => widget.onFix(to));
    final pick = open(hasAccounts ? 'Choose Account…' : 'Add Account…', SyncFix.account);
    return switch (problem) {
      SyncRemoteRewritten() => [
        fix('sync-reset', 'Reset to Remote…', _reset, variant: .destructive),
        fix('sync-merge-anyway', 'Merge Anyway', () => _run(sync.mergeRewrittenRemote), variant: .outline),
      ],
      SyncWaitingForWifi() => [
        fix(
          'sync-use-cellular',
          'Use Mobile Data',
          () => _run(() async {
            await sync.updateSettings(widget.state.settings.copyWith(syncOnCellular: true));
            await sync.syncNow();
          }),
        ),
      ],
      SyncAuthFailed() when signedIn => [open('Sign In Again…', SyncFix.signIn, 'sync-sign-in')],
      SyncAuthFailed() ||
      SyncForbidden() when account != null && !signedIn => [open('Update Token…', SyncFix.token)],
      SyncForbidden() when signedIn => [
        if (ref.read(gitHubAppProvider).installPage case final page?)
          fix(
            'sync-install-app',
            'Install on a Repository',
            () => launchUrl(page, mode: LaunchMode.externalApplication),
          )
        else
          pick,
      ],
      SyncAuthFailed() ||
      SyncForbidden() ||
      SyncNoAccount() ||
      SyncReadOnly() ||
      SyncRepositoryNotFound() => [pick],
      SyncEncryptionLost() => [
        fix('sync-keep-encryption', 'Keep Encrypted', () => _run(sync.keepEncryption)),
        fix('sync-allow-plain', 'Upload Readable', () => _run(sync.allowUnencrypted), variant: .destructive),
      ],
      SyncEncryptionLocked() => [open('Enter the Key…', SyncFix.unlock, 'sync-unlock')],
      _ => const [],
    };
  }

  static IconData _icon(SyncState s) => switch (s.problem) {
    SyncAuthFailed() || SyncForbidden() || SyncNoAccount() => FLucideIcons.keyRound,
    SyncEncryptionLocked() || SyncEncryptionLost() => AppIcons.encrypted,
    final problem? when !problem.isTemporary => AppIcons.warning,
    _ => syncIcon(s),
  };

  /// Under the state: "Last synced 2 hours ago · 3 changes wait", what the title already says left
  /// out; when all is well, when it looks next.
  static String _since(SyncState s, DateTime now) {
    final waiting = waitingCount(s), last = s.lastSync, next = s.nextCheck;
    if (s.problem == null && waiting == 0) {
      return next != null && s.settings.autoSync && next.isAfter(now)
          ? 'Next check ${syncTimeFromNow(next, now)}'
          : '';
    }
    return [
      last == null ? 'Not synced yet' : 'Last synced ${relativeTime(last, now)}',
      if (s.problem != null && waiting > 0) waiting == 1 ? '1 change waits' : '$waiting changes wait',
    ].join(' · ');
  }
}

/// The card's buttons, as wide as it: two short ones side by side, else one under another.
class _Actions extends StatelessWidget {
  const _Actions(this.actions);

  final List<(String, Widget Function(String label))> actions;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final beside =
        actions.length == 2 &&
        actions.every((a) => a.$1.length <= 14) &&
        MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    final buttons = [for (final (label, button) in actions) button(label)];
    return beside
        ? Row(
            spacing: gap,
            children: [for (final b in buttons) Expanded(child: b)],
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: buttons);
  }
}

/// The bar of the download or upload running, and how much of it is done.
class _Transfer extends StatelessWidget {
  const _Transfer(this.progress);

  final GitProgress? progress;

  @override
  Widget build(BuildContext context) {
    final amount = progress == null ? null : gitProgressAmount(progress!);
    return Row(
      key: const Key('sync-progress'),
      spacing: context.tokens.gap,
      children: [
        Expanded(child: ShareBar(progress?.fraction)),
        if (amount != null)
          Text(
            amount,
            style: context.text.mutedXs.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
      ],
    );
  }
}

/// Asks before the vault is made what the repository has; true to go on.
Future<bool> askReset(BuildContext context, {required String id}) => askConfirm(
  context,
  id: id,
  title: 'Reset to the remote?',
  message:
      'This vault will match the repository. Files that differ are copied to the vault’s trash '
      'first (“Before reset”).',
  action: 'Reset',
  destructive: true,
);
