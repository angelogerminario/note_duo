import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'git_words.dart';

/// The repositories a GitHub account reaches, last pushed first, to pick the one to clone or
/// connect (internal 138). A search narrows them; the first 50 are listed. [onNew]: New
/// Repository first (internal 1170), [newDetail] its words.
class GitHubRepoPicker extends ConsumerStatefulWidget {
  const GitHubRepoPicker({
    super.key,
    required this.account,
    required this.onPicked,
    this.onNew,
    this.newDetail,
  });

  final GitAccount account;
  final ValueChanged<GitHubRepo> onPicked;
  final VoidCallback? onNew;
  final String? newDetail;

  @override
  ConsumerState<GitHubRepoPicker> createState() => _GitHubRepoPickerState();
}

class _GitHubRepoPickerState extends ConsumerState<GitHubRepoPicker> {
  static const _shown = 50;

  final _search = TextEditingController();
  List<GitHubRepo>? _repos;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _repos = null;
      _error = null;
    });
    try {
      final store = await ref.read(gitAccountsProvider.future);
      final credentials = await store.credentialsFor(widget.account);
      if (credentials == null) throw const GitAuthFailed();
      final repos = await ref.read(gitHubReposProvider).list(credentials.token);
      if (mounted) setState(() => _repos = repos);
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeGitError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final repos = _repos;
    final query = _search.text.trim().toLowerCase();
    final matching = [
      for (final r in repos ?? const <GitHubRepo>[])
        if (query.isEmpty || r.fullName.toLowerCase().contains(query)) r,
    ];
    final installPage = ref.watch(gitHubAppProvider).installPage;
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        if (widget.onNew case final onNew?)
          SettingsSection(
            children: [
              SettingsLink(
                key: const Key('git-repo-new'),
                icon: AppIcons.add,
                title: 'New Repository',
                detail: widget.newDetail,
                onPressed: onNew,
              ),
            ],
          ),
        Text(
          'Repositories ${widget.account.login ?? widget.account.username} can access, newest '
          'changes first',
          style: context.text.mutedSm,
        ),
        SearchBox(
          key: const Key('git-repo-search'),
          control: .managed(controller: _search),
          autocorrect: false,
        ),
        if (_error case final error?) ...[
          ErrorAlert(title: 'Couldn’t list the repositories', message: error),
          FButton(
            key: const Key('git-repos-retry'),
            variant: .outline,
            onPress: _load,
            child: const Text('Try Again'),
          ),
        ] else if (repos == null)
          const Row(children: [ButtonSpinner()])
        else ...[
          SettingsSection(
            footer: matching.length > _shown
                ? '${matching.length - _shown} more. Search to find them.'
                : matching.isEmpty
                ? (repos.isEmpty ? 'No repositories' : nothingFound(_search.text))
                : null,
            children: [
              for (final repo in matching.take(_shown))
                SettingsLink(
                  key: Key('git-repo-${repo.fullName}'),
                  icon: repo.isPrivate ? AppIcons.encrypted : FLucideIcons.bookOpen,
                  title: repo.fullName,
                  detail: [
                    if (repo.isPrivate) 'Private',
                    if (!repo.canPush) 'Read-only',
                    if (repo.pushedAt case final at?) 'changed ${relativeTime(at.toLocal(), now)}',
                  ].join(' · '),
                  onPressed: () => widget.onPicked(repo),
                ),
            ],
          ),
          if (installPage != null)
            LinkAction(
              key: const Key('git-repos-install-app'),
              label: 'Not listed? Install Note Duo on it',
              icon: FLucideIcons.externalLink,
              onPress: () => launchUrl(installPage, mode: LaunchMode.externalApplication),
            ),
        ],
      ],
    );
  }
}
