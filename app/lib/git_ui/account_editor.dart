import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart' show GitAuthFailed, GitException;

import '../design/design.dart';
import '../platform/system_words.dart';
import '../platform/web_pages.dart';
import '../services/services.dart';
import 'git_words.dart';

/// Adds a token for a host, or a new token to [existing]. GitHub tokens are checked first (who they
/// belong to, when they expire); a refused one isn't saved. The token goes to the Keychain.
/// [onSaved] gets the account.
class GitAccountEditor extends ConsumerStatefulWidget {
  const GitAccountEditor({super.key, this.host = 'github.com', this.existing, required this.onSaved});

  final String host;
  final GitAccount? existing;
  final ValueChanged<GitAccount> onSaved;

  @override
  ConsumerState<GitAccountEditor> createState() => _GitAccountEditorState();
}

class _GitAccountEditorState extends ConsumerState<GitAccountEditor> with BusyState {
  late final _host = TextEditingController(text: widget.existing?.host ?? widget.host);
  late final _username = TextEditingController(text: widget.existing?.username ?? '');
  final _token = TextEditingController();

  @override
  void initState() {
    super.initState();
    for (final c in [_host, _token]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _host.dispose();
    _username.dispose();
    _token.dispose();
    super.dispose();
  }

  String get _hostName => _host.text.trim().toLowerCase();

  Future<void> _save() => runBusy(() async {
    final token = _token.text.trim();
    TokenInfo? info;
    try {
      info = await ref.read(gitTokenCheckProvider)(_hostName, token);
    } on GitAuthFailed {
      rethrow;
    } on GitException {
      // Offline or the API is down: saved unchecked; the first sync tells.
    }
    final accounts = await ref.read(gitAccountsProvider.future);
    final username = _username.text.trim();
    final account = await accounts.save(
      existing: widget.existing,
      host: _hostName,
      username: username.isEmpty ? (info?.login ?? 'git') : username,
      token: token,
      login: info?.login,
      tokenExpires: info?.expires,
    );
    if (mounted) widget.onSaved(account);
  }, describe: describeGitError);

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final page = tokenPage(_hostName);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        if (widget.existing == null)
          _field(
            const Key('git-token-host'),
            _host,
            'Host',
            FLucideIcons.server,
            hint: 'github.com',
            keyboard: TextInputType.url,
          ),
        _field(
          const Key('git-token-username'),
          _username,
          'User name',
          FLucideIcons.user,
          hint: 'Any on GitHub',
        ),
        FTextField.password(
          key: const Key('git-token'),
          control: .managed(controller: _token),
          enabled: !busy,
          label: const Text('Personal access token'),
          autofillHints: const [],
          prefixBuilder: (context, style, _, variants) =>
              FTextField.prefixIconBuilder(context, style, variants, const Icon(FLucideIcons.keyRound)),
          description: Text(
            'The token stays in ${SystemWords.here.keyStore}, never in the vault. On GitHub, make a '
            'fine-grained token with “Contents: Read and write” on the repository.',
            style: const TextStyle(height: 1.4),
          ),
        ),
        if (page != null)
          LinkAction(
            key: const Key('git-token-page'),
            label: 'Create a token on ${hostLabel(_hostName)}',
            icon: FLucideIcons.externalLink,
            onPress: () => unawaited(ref.read(webPagesProvider)(page)),
          ),
        if (problem case final error?) ErrorAlert(title: 'The token wasn’t saved', message: error),
        FButton(
          key: const Key('git-token-save'),
          onPress: busy || _token.text.trim().isEmpty || !_hostName.contains('.') ? null : _save,
          prefix: busy ? const ButtonSpinner() : null,
          child: const Text('Save Token'),
        ),
      ],
    );
  }

  /// A text field with its [label] above it and [icon] inside.
  Widget _field(
    Key key,
    TextEditingController controller,
    String label,
    IconData icon, {
    String? hint,
    TextInputType? keyboard,
  }) => FTextField(
    key: key,
    control: .managed(controller: controller),
    enabled: !busy,
    label: Text(label),
    hint: hint,
    keyboardType: keyboard,
    autocorrect: false,
    prefixBuilder: (context, style, variants) =>
        FTextField.prefixIconBuilder(context, style, variants, Icon(icon)),
  );
}
