import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'account_editor.dart';
import 'account_picker.dart';
import 'git_words.dart';
import 'github_sign_in_panel.dart';

enum _Side { main, token, signIn }

/// The step a problem's button opens the account on: a new token, the sign-in.
enum GitAccountStep { token, signIn }

/// The sync panel's "Account": the repository and the account that reaches it, picked at once; a
/// sign-in or a token added in place. With a [step] it opens on it and is done with it (the sync
/// card's "Update Token…", "Sign In Again…").
class GitAccountPage extends ConsumerStatefulWidget {
  const GitAccountPage({super.key, required this.onBack, this.step});

  final VoidCallback onBack;
  final GitAccountStep? step;

  @override
  ConsumerState<GitAccountPage> createState() => _GitAccountPageState();
}

class _GitAccountPageState extends ConsumerState<GitAccountPage> {
  late var _side = switch (widget.step) {
    null => _Side.main,
    GitAccountStep.token => _Side.token,
    GitAccountStep.signIn => _Side.signIn,
  };
  String? _error;

  void _use(GitVaultSettings s, String? accountId) {
    final sync = ref.read(vaultSyncProvider);
    final next = s.copyWith(accountId: accountId);
    if (sync == null || next == s) return;
    unawaited(
      sync.updateSettings(next).catchError((Object e) {
        if (mounted) setState(() => _error = describeGitError(e));
      }),
    );
  }

  /// Back from a step: to the account, or out when the page opened on the step.
  void _leaveStep() => widget.step == null ? setState(() => _side = _Side.main) : widget.onBack();

  void _added(GitAccount account, GitVaultSettings s) {
    _use(s, account.id);
    _leaveStep();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(syncStateProvider).value?.settings;
    if (s == null) return PanelTitle('Account', onBack: widget.onBack);
    return LightMorphPages(
      child: KeyedSubtree(key: ValueKey(_side), child: _page(s)),
    );
  }

  Widget _page(GitVaultSettings s) {
    final gap = context.tokens.gap;
    final address = GitRemoteAddress.tryParse(s.remoteUrl);
    final account = ref.watch(gitAccountsProvider).value?.account(s.accountId);
    final renewed = account == null || account.oauth ? null : account;
    return switch (_side) {
      _Side.token => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          PanelTitle(renewed == null ? 'Add a Token' : 'Update the Token', onBack: _leaveStep),
          GitAccountEditor(
            host: address?.host ?? 'github.com',
            existing: renewed,
            onSaved: (a) => _added(a, s),
          ),
        ],
      ),
      _Side.signIn => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          PanelTitle('Sign in with GitHub', onBack: _leaveStep),
          GitHubSignInPanel(onSignedIn: (a) => _added(a, s)),
        ],
      ),
      _Side.main => Column(
        key: const Key('git-account-page'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          PanelTitle('Account', onBack: widget.onBack),
          SettingsSection(
            title: 'Repository',
            footer: 'The branch and the repository were set when the vault was connected.',
            children: [
              SettingsValue(
                icon: FLucideIcons.folderGit2,
                title: address?.displayName ?? s.remoteUrl,
                detail: 'Branch ${s.branch}',
              ),
            ],
          ),
          AccountPicker(
            host: address?.host,
            accountId: s.accountId,
            enabled: true,
            onChanged: (id) => _use(s, id),
            onAddToken: () => setState(() => _side = _Side.token),
            onSignIn: () => setState(() => _side = _Side.signIn),
          ),
          if (account != null && !account.oauth && account.lastFailure != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FButton(
                key: const Key('git-update-token'),
                variant: .outline,
                size: .sm,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.keyRound),
                onPress: () => setState(() => _side = _Side.token),
                child: const Text('Update the Token…'),
              ),
            ),
          if (_error case final error?) ErrorAlert(title: 'Couldn’t change the account', message: error),
        ],
      ),
    };
  }
}
