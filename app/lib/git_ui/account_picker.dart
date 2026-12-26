import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/services.dart';

/// The account a repository is reached with: the host's accounts, or none (a public
/// repository), and the ways to add one: Sign in with GitHub (when its app is set up and the
/// host is GitHub) and a token.
class AccountPicker extends ConsumerWidget {
  const AccountPicker({
    super.key,
    required this.host,
    required this.accountId,
    required this.enabled,
    required this.onChanged,
    required this.onAddToken,
    required this.onSignIn,
  });

  /// The repository's host; null before there is an address (every account then).
  final String? host;
  final String? accountId;
  final bool enabled;
  final ValueChanged<String?> onChanged;
  final VoidCallback onAddToken;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    final store = ref.watch(gitAccountsProvider).value;
    final host = this.host;
    final accounts = store == null
        ? const <GitAccount>[]
        : (host == null ? store.accounts : store.forHost(host));
    final signIn = ref.watch(gitHubAppProvider).isConfigured && (host == null || host == 'github.com');
    String name(String id) => store?.account(id)?.displayName ?? _none;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        FSelect<String>.rich(
          key: const Key('git-account'),
          label: const Text('Account'),
          enabled: enabled,
          format: name,
          control: .lifted(
            value: accountId ?? '',
            onChange: (id) => onChanged(id == null || id.isEmpty ? null : id),
          ),
          children: [
            FSelectItem(key: const Key('git-account-none'), title: const Text(_none), value: ''),
            for (final account in accounts)
              FSelectItem(
                key: Key('git-account-${account.id}'),
                title: Text(account.displayName),
                value: account.id,
              ),
          ],
        ),
        Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            if (signIn)
              FButton(
                key: const Key('git-sign-in'),
                variant: .outline,
                size: .sm,
                mainAxisSize: .min,
                onPress: enabled ? onSignIn : null,
                prefix: const GitHubMark(),
                child: const Text('Sign in with GitHub'),
              ),
            FButton(
              key: const Key('git-add-token'),
              variant: .outline,
              size: .sm,
              mainAxisSize: .min,
              onPress: enabled ? onAddToken : null,
              prefix: const Icon(FLucideIcons.keyRound),
              child: const Text('Add a Token…'),
            ),
          ],
        ),
      ],
    );
  }

  static const _none = 'No account (public repository)';
}
