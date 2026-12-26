import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../platform/system_words.dart';
import '../services/services.dart';
import 'account_editor.dart';
import 'github_sign_in_panel.dart';

/// Settings › Git Accounts: the accounts of every vault on this device, what's wrong with one
/// (refused, expired), a new token or a new sign-in for it in place, and Remove, which asks first.
class GitAccountsPage extends ConsumerStatefulWidget {
  const GitAccountsPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<GitAccountsPage> createState() => _GitAccountsPageState();
}

/// The list, or the editor (a token, for [_GitAccountsPageState._editing] or a new account),
/// or the sign-in.
enum _Side { list, token, signIn }

class _GitAccountsPageState extends ConsumerState<GitAccountsPage> {
  var _side = _Side.list;
  GitAccount? _editing;

  void _show(_Side side, [GitAccount? editing]) => setState(() {
    _side = side;
    _editing = editing;
  });

  Future<void> _remove(GitAccountStore store, GitAccount account) async {
    final sure = await askConfirm(
      context,
      id: 'git-account-remove',
      title: 'Remove “${account.login ?? account.username}”?',
      message:
          'Vaults that use it stop uploading until you choose another account. The token is '
          'deleted from this device.',
      action: 'Remove',
      destructive: true,
    );
    if (sure) await store.remove(account);
  }

  @override
  Widget build(BuildContext context) => LightMorphPages(
    child: KeyedSubtree(key: ValueKey((_side, _editing?.id)), child: _page(context)),
  );

  Widget _page(BuildContext context) {
    final gap = context.tokens.gap;
    final store = ref.watch(gitAccountsProvider).value;
    void back() => _show(_Side.list);
    switch (_side) {
      case _Side.token:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap * 2,
          children: [
            PanelTitle(_editing == null ? 'Add a Token' : 'Update the Token', onBack: back),
            GitAccountEditor(
              host: _editing?.host ?? 'github.com',
              existing: _editing,
              onSaved: (_) => back(),
            ),
          ],
        );
      case _Side.signIn:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap * 2,
          children: [
            PanelTitle('Sign in with GitHub', onBack: back),
            GitHubSignInPanel(onSignedIn: (_) => back()),
          ],
        );
      case _Side.list:
    }
    final canSignIn = ref.watch(gitHubAppProvider).isConfigured;
    return KeyedSubtree(
      key: const Key('git-accounts-page'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 3,
        children: [
          PanelTitle('Git Accounts', onBack: widget.onBack),
          if (store != null)
            ListenableBuilder(
              listenable: store,
              builder: (context, _) => SettingsSection(
                title: 'On This Device',
                footer: [
                  if (store.accounts.isEmpty)
                    canSignIn
                        ? 'No accounts yet. Sign in with GitHub or add a token to sync private repositories '
                              'or to upload changes.'
                        : 'No accounts yet. Add a token to sync private repositories or to upload changes.',
                  'Tokens and sign-ins are kept in ${SystemWords.here.keyStore} and only sent to their host.',
                ].join(' '),
                children: [
                  for (final account in store.accounts)
                    _AccountCard(
                      account: account,
                      onRenew: () => account.oauth ? _show(_Side.signIn) : _show(_Side.token, account),
                      onRemove: () => _remove(store, account),
                    ),
                ],
              ),
            ),
          Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              if (canSignIn)
                FButton(
                  key: const Key('git-accounts-sign-in'),
                  mainAxisSize: .min,
                  prefix: const GitHubMark(),
                  onPress: () => _show(_Side.signIn),
                  child: const Text('Sign in with GitHub'),
                ),
              FButton(
                key: const Key('git-accounts-add-token'),
                variant: .outline,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.keyRound),
                onPress: () => _show(_Side.token),
                child: const Text('Add a Token…'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.onRenew,
    required this.onRemove,
  });

  final GitAccount account;
  final VoidCallback onRenew, onRemove;

  /// What's wrong with it, or when it ends; red when it doesn't work.
  (String, bool)? _status(DateTime now) {
    if (account.lastFailure != null) {
      return (
        account.oauth ? 'Refused. Sign in again.' : 'Refused by ${account.host}. Update the token.',
        true,
      );
    }
    if (account.isExpired(now)) return (account.oauth ? 'Signed out. Sign in again.' : 'Token expired', true);
    if (account.tokenExpires case final ends?) {
      return (
        '${account.oauth ? 'Sign in again by' : 'Token expires'} ${abbreviatedDate(ends.toLocal())}',
        false,
      );
    }
    return null;
  }

  /// Built inside its section's tile ([SettingsSection]): its words wrap, not cut to the
  /// tile's one line.
  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final status = _status(DateTime.now());
    final colors = context.theme.colors;
    Widget iconButton(String key, IconData icon, String label, VoidCallback onPress, {Color? color}) =>
        toolbarTip(label, FButton.icon(
      key: Key(key),
      variant: .ghost,
      size: .sm,
      semanticsLabel: label,
      onPress: onPress,
      child: Icon(icon, color: color),
    ));
    return DefaultTextStyle(
      key: Key('git-account-row-${account.id}'),
      style: DefaultTextStyle.of(context).style.copyWith(height: 1.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          Row(
            spacing: gap,
            children: [
              if (account.oauth) const GitHubMark() else const Icon(FLucideIcons.keyRound),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.login ?? account.username,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      account.oauth ? '${account.host} · signed in' : account.host,
                      style: context.text.mutedXs,
                    ),
                    if (status case (final text, final bad))
                      Text(
                        text,
                        style: context.text.mutedXs.copyWith(color: bad ? colors.destructive : null),
                      ),
                  ],
                ),
              ),
              iconButton(
                'git-account-renew-${account.id}',
                account.oauth ? FLucideIcons.logIn : FLucideIcons.keyRound,
                account.oauth ? 'Sign In Again' : 'Update the Token',
                onRenew,
              ),
              iconButton('git-account-remove-${account.id}', AppIcons.delete, 'Remove', onRemove, color: colors.destructive),
            ],
          ),
        ],
      ),
    );
  }
}
