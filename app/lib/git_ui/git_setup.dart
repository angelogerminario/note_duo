import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:git_crypt/git_crypt.dart' show VaultKeyRecord;
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'account_editor.dart';
import 'encryption_words.dart';
import 'git_setup_steps.dart';
import 'git_words.dart';
import 'github_repo_picker.dart';
import 'github_sign_in_panel.dart';
import 'new_repository.dart';
import 'turn_on_encryption.dart';

/// Whether the setup clones a repository into a new vault or connects the open one.
enum GitSetupMode { clone, connect }

enum _Step { where, signIn, token, server, repos, newRepo, key, download, done }

/// Connecting a vault to git a step at a time (internal 423): where (GitHub or another server),
/// the sign-in or a token, the repository, the download, then what was set up, after the key when
/// the repository is encrypted. The branch is the repository's default one and the name, email and
/// device are filled in (Sync › Options changes them). Steps change with the toolbar's morph.
class GitSetup extends ConsumerStatefulWidget {
  const GitSetup({super.key, required this.mode, this.onBack, required this.onDone});

  final GitSetupMode mode;

  /// Back from the first step (Add Vault's kinds); null: the host has its own way back.
  final VoidCallback? onBack;

  /// The last step's button: the vault is open and connected.
  final VoidCallback onDone;

  @override
  ConsumerState<GitSetup> createState() => _GitSetupState();
}

class _GitSetupState extends ConsumerState<GitSetup> {
  var _step = _Step.where;
  final _before = <_Step>[];
  final _address = TextEditingController();
  final _progress = ValueNotifier(const GitProgress(GitPhase.connecting));
  String? _accountId;
  String? _error;
  var _notInstalled = false;

  /// The repository being downloaded: its address and the name shown.
  var _url = '', _name = '';
  GitVaultRequest? _request;

  /// The repository New Repository made (kept if the key step is left and Create is pressed
  /// again with the same name), and the key it is encrypted with from its first commit.
  GitHubRepo? _created;
  String? _encryptWith;

  bool get _clone => widget.mode == GitSetupMode.clone;
  GitAccountStore? get _accounts => ref.read(gitAccountsProvider).value;

  @override
  void initState() {
    super.initState();
    _address.addListener(_fitAccount);
  }

  /// Keeps the account when it fits the address's host, else picks the host's first.
  void _fitAccount() {
    final host = GitRemoteAddress.tryParse(_address.text)?.host;
    final accounts = host == null ? null : _accounts?.forHost(host);
    if (accounts == null || accounts.any((a) => a.id == _accountId)) return;
    setState(() => _accountId = accounts.firstOrNull?.id);
  }

  @override
  void dispose() {
    _address.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _go(_Step next) => setState(() {
    _before.add(_step);
    _step = next;
    _error = null;
  });

  void _back() => setState(() {
    _step = _before.removeLast();
    _error = null;
  });

  int get _number => switch (_step) {
    _Step.where => 1,
    _Step.signIn || _Step.token => 2,
    _Step.repos || _Step.server || _Step.newRepo || _Step.key => 3,
    _ => 4,
  };

  /// GitHub: its account when there is one, else a sign-in (a token without the app).
  void _gitHub() {
    final accounts = _accounts?.forHost('github.com') ?? const <GitAccount>[];
    final account = accounts.where((a) => a.oauth).firstOrNull ?? accounts.firstOrNull;
    if (account != null) {
      _accountId = account.id;
      _go(_Step.repos);
    } else {
      _go(ref.read(gitHubAppProvider).isConfigured ? _Step.signIn : _Step.token);
    }
  }

  /// An account signed in or added: back to the address when it came from there, else on to
  /// the repositories (back from them goes to the start, not to the sign-in again).
  void _accountAdded(GitAccount account) {
    _accountId = account.id;
    if (_before.lastOrNull == _Step.server) return _back();
    setState(() => _step = _Step.repos);
  }

  /// New Repository's Create: the repository made on GitHub (or the one made already under that
  /// name), then the key when it is to be encrypted, else the download. An error's words.
  Future<String?> _createRepo(String name, {required bool private, required bool encrypt}) async {
    final store = _accounts;
    final account = store?.account(_accountId);
    try {
      var repo = _created;
      if (repo == null || repo.fullName.split('/').last != name) {
        final credentials = account == null ? null : await store!.credentialsFor(account);
        if (credentials == null) throw const GitAuthFailed();
        repo = _created = await ref
            .read(gitHubReposProvider)
            .create(credentials.token, name: name, private: private);
      }
      if (!mounted) return null;
      if (encrypt) {
        _go(_Step.key);
      } else {
        unawaited(_download(repo.cloneUrl, repo.fullName));
      }
      return null;
    } on Object catch (e) {
      return describeGitError(e);
    }
  }

  /// The new repository's key: kept (by fingerprint) and its notes encrypted from the first
  /// commit.
  Future<void> _keyChosen(VaultKeyRecord record) async {
    final repo = _created;
    if (repo == null) return;
    try {
      await ref.read(vaultKeyStoreProvider).save(record);
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeKeyError(e));
      return;
    }
    if (mounted) unawaited(_download(repo.cloneUrl, repo.fullName, encryptWith: record.fingerprint));
  }

  Future<void> _download(String url, String name, {String? encryptWith}) async {
    _url = url;
    _name = name;
    _encryptWith = encryptWith;
    if (_step != _Step.download) _go(_Step.download);
    setState(() => _error = null);
    _progress.value = const GitProgress(GitPhase.connecting);
    final store = _accounts;
    final account = store?.account(_accountId);
    final device = defaultDeviceName;
    try {
      final credentials = account == null ? null : await store!.credentialsFor(account);
      GitVaultRequest request(String? branch) => GitVaultRequest(
        url: url,
        branch: branch,
        accountId: account?.id,
        credentials: credentials,
        authorName: account?.login ?? account?.username ?? device,
        authorEmail: defaultEmail(account),
        deviceName: device,
        syncOnCellular: true,
        encryptWith: encryptWith,
      );
      final refs = await (await ref.read(vaultHostProvider.future)).gitBranches(request(null));
      final chosen = request(refs.defaultBranch ?? refs.branches.firstOrNull ?? 'main');
      _request = chosen;
      final vaults = ref.read(openVaultProvider.notifier);
      void progress(GitProgress p) => _progress.value = p;
      await (_clone
          ? vaults.cloneGit(chosen, progress: progress)
          : vaults.connectGit(chosen, progress: progress));
      if (!mounted) return;
      setState(() {
        _step = _Step.done;
        _before.clear();
      });
    } on Object catch (e) {
      if (mounted) setState(() => _failed(e, signedIn: account?.oauth ?? false));
    }
  }

  void _failed(Object error, {required bool signedIn}) {
    final gitHubApp = ref.read(gitHubAppProvider).installPage != null;
    _notInstalled = signedIn && gitHubApp && (error is GitRepositoryNotFound || error is GitForbidden);
    _error = switch (error) {
      _ when _notInstalled =>
        'Note Duo can’t access this repository. Install its GitHub App on it, then try again.',
      GitAuthFailed() when signedIn => 'GitHub no longer accepts this sign-in. Go back and sign in again.',
      _ => describeGitError(error),
    };
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final back = switch (_step) {
      _Step.done => null,
      _Step.download when _error == null => null,
      _ when _before.isNotEmpty => _back,
      _ => widget.onBack,
    };
    // The way back is beside the step's question (in a panel's header: SetupLead).
    return Column(
      key: const Key('git-setup'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 2,
      children: [
        SetupStepBar(step: _number),
        SetupBack(
          back: back,
          child: LightMorphPages(
            child: KeyedSubtree(key: ValueKey(_step), child: _page()),
          ),
        ),
      ],
    );
  }

  Widget _page() {
    final gap = context.tokens.gap;
    final account = ref.watch(gitAccountsProvider).value?.account(_accountId);
    return switch (_step) {
      _Step.where => SetupWhere(
        clone: _clone,
        copied:
            !_clone && ref.watch(openVaultProvider.select((s) => s.value?.record.kind)) == VaultKind.folder,
        onGitHub: _gitHub,
        onServer: () => _go(_Step.server),
      ),
      _Step.signIn => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          const SetupLead('Sign in with GitHub'),
          GitHubSignInPanel(onSignedIn: _accountAdded),
        ],
      ),
      _Step.token => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          const SetupLead('Add a Token'),
          GitAccountEditor(
            host: GitRemoteAddress.tryParse(_address.text)?.host ?? 'github.com',
            onSaved: _accountAdded,
          ),
        ],
      ),
      _Step.repos when account != null => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          const SetupLead('Which repository?'),
          GitHubRepoPicker(
            account: account,
            onPicked: (repo) => _download(repo.cloneUrl, repo.fullName),
            onNew: account.host == 'github.com' ? () => _go(_Step.newRepo) : null,
            newDetail: _clone
                ? 'An empty private repository for a new vault'
                : 'An empty private repository for this vault',
          ),
          LinkAction(
            key: const Key('git-setup-type-address'),
            label: 'Type an address instead',
            icon: AppIcons.link,
            onPress: () => _go(_Step.server),
          ),
        ],
      ),
      _Step.repos => const SizedBox.shrink(),
      _Step.newRepo => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          SetupLead(
            'New Repository',
            detail:
                'Creates an empty repository on '
                '${account?.login ?? account?.username ?? 'GitHub'}.${_clone ? '' : ' This vault’s notes upload at the first sync.'}',
          ),
          NewRepositoryForm(
            name: _clone ? 'Notes' : ref.read(openVaultProvider).value?.record.name ?? 'Notes',
            canEncrypt: _clone || !(ref.read(openVaultProvider).value?.encryption?.isOn ?? false),
            onCreate: _createRepo,
          ),
        ],
      ),
      _Step.key => TurnOnEncryption.keyOnly(
        vaultName: _created?.fullName.split('/').last ?? 'Notes',
        onClose: _back,
        onKey: (record) => unawaited(_keyChosen(record)),
      ),
      _Step.server => SetupServer(
        address: _address,
        accountId: _accountId,
        onAccount: (id) => setState(() => _accountId = id),
        onAddToken: () => _go(_Step.token),
        onSignIn: () => _go(_Step.signIn),
        onContinue: () {
          final address = GitRemoteAddress.tryParse(_address.text);
          if (address != null) unawaited(_download(address.url, address.displayName));
        },
      ),
      _Step.download => SetupDownload(
        clone: _clone,
        name: _name,
        progress: _progress,
        error: _error,
        installPage: _notInstalled ? ref.watch(gitHubAppProvider).installPage : null,
        onRetry: () => unawaited(_download(_url, _name, encryptWith: _encryptWith)),
      ),
      _Step.done => SetupDone(clone: _clone, name: _name, request: _request!, onDone: widget.onDone),
    };
  }
}
