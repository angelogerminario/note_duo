import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'account_picker.dart';
import 'encryption_page.dart' show EncryptionStatus, encryptionStatusOf;
import 'key_entry.dart';
import 'sync_words.dart' show syncStatusLine;
import 'transfer_progress.dart';

/// The steps as short bars, the ones reached filled, and "2 of 4".
class SetupStepBar extends StatelessWidget {
  const SetupStepBar({super.key, required this.step, this.of = 4});

  final int step, of;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final gap = context.tokens.gap;
    return Row(
      spacing: gap,
      children: [
        Expanded(
          child: Row(
            spacing: gap / 2,
            children: [
              for (var i = 1; i <= of; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: context.motion(Motion.light),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= step ? colors.primary : colors.muted,
                      borderRadius: BorderRadius.all(context.tokens.capsule(4)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Text('$step of $of', key: const Key('git-setup-step'), style: context.text.mutedXs),
      ],
    );
  }
}

/// A step's question, and a line under it. In a panel the question is the panel's title, in
/// its header with the way back ([onBack], else the setup's [SetupBack]); elsewhere it is
/// drawn here, after a back chevron ([PanelTitle]).
class SetupLead extends StatelessWidget {
  const SetupLead(this.title, {super.key, this.detail, this.onBack});

  final String title;
  final String? detail;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final back = onBack ?? SetupBack.maybeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: PanelTitle.drawnHere(context) ? context.tokens.gap / 2 : 0,
      children: [
        PanelTitle(title, onBack: back, style: context.text.lg.semiBold),
        if (detail case final detail?) Text(detail, style: context.text.mutedSm.copyWith(height: 1.4)),
      ],
    );
  }
}

/// The way back from the step a setup shows (none while it can't go back), for its
/// [SetupLead].
class SetupBack extends InheritedWidget {
  const SetupBack({super.key, required this.back, required super.child});

  final VoidCallback? back;

  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SetupBack>()?.back;

  @override
  bool updateShouldNotify(SetupBack oldWidget) => back != oldWidget.back;
}

/// The first step: GitHub or another git server. [copied]: the open vault is a picked
/// folder, so a copy of it is what gets connected.
class SetupWhere extends StatelessWidget {
  const SetupWhere({
    super.key,
    required this.clone,
    required this.copied,
    required this.onGitHub,
    required this.onServer,
  });

  final bool clone, copied;
  final VoidCallback onGitHub, onServer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: context.tokens.gap * 2,
    children: [
      if (clone)
        const SetupLead('Choose a repository', detail: 'Its notes are downloaded and kept in sync.')
      else
        const SetupLead(
          'Where to sync?',
          detail: 'Your notes sync through a git repository. If it already has files, both are kept.',
        ),
      if (copied)
        const FAlert(
          icon: Icon(AppIcons.info),
          title: Text('A copy is connected'),
          subtitle: Text(
            'Git could damage files in the folder you picked, so Note Duo makes a copy on this '
            'device and connects the copy. The original doesn’t change.',
            style: TextStyle(height: 1.4),
          ),
        ),
      TileGroup(
        children: [
          FTile(
            key: const Key('git-setup-github'),
            prefix: const GitHubMark(),
            title: const Text('GitHub'),
            subtitle: const Text('Connect it, then pick the repository'),
            suffix: const Icon(FLucideIcons.chevronRight),
            onPress: onGitHub,
          ),
          FTile(
            key: const Key('git-setup-server'),
            prefix: const Icon(FLucideIcons.server),
            title: const Text('Another Git Server'),
            subtitle: const Text('GitLab, Gitea or your own server'),
            suffix: const Icon(FLucideIcons.chevronRight),
            onPress: onServer,
          ),
        ],
      ),
    ],
  );
}

/// Another server: the repository's address and the account that reaches it.
class SetupServer extends StatelessWidget {
  const SetupServer({
    super.key,
    required this.address,
    required this.accountId,
    required this.onAccount,
    required this.onAddToken,
    required this.onSignIn,
    required this.onContinue,
  });

  final TextEditingController address;
  final String? accountId;
  final ValueChanged<String?> onAccount;
  final VoidCallback onAddToken, onSignIn, onContinue;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: address,
    builder: (context, _) {
      final parsed = GitRemoteAddress.tryParse(address.text);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap * 1.5,
        children: [
          const SetupLead(
            'Which repository?',
            detail:
                'Enter its address and choose an account. Public repositories don’t need one to download.',
          ),
          FTextField(
            key: const Key('git-address'),
            control: .managed(controller: address),
            label: const Text('Address'),
            hint: 'https://git.example.com/you/notes',
            keyboardType: TextInputType.url,
            autocorrect: false,
            prefixBuilder: (context, style, variants) =>
                FTextField.prefixIconBuilder(context, style, variants, const Icon(AppIcons.link)),
          ),
          AccountPicker(
            host: parsed?.host,
            accountId: accountId,
            enabled: true,
            onChanged: onAccount,
            onAddToken: onAddToken,
            onSignIn: onSignIn,
          ),
          FButton(
            key: const Key('git-setup-continue'),
            onPress: parsed == null ? null : onContinue,
            child: const Text('Continue'),
          ),
        ],
      );
    },
  );
}

/// The download (or the upload of a vault connected): its progress, or why it failed.
class SetupDownload extends StatelessWidget {
  const SetupDownload({
    super.key,
    required this.clone,
    required this.name,
    required this.progress,
    required this.error,
    required this.installPage,
    required this.onRetry,
  });

  final bool clone;
  final String name;
  final ValueNotifier<GitProgress> progress;
  final String? error;

  /// GitHub's page to install the app on the repository, when that is why it failed.
  final Uri? installPage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: context.tokens.gap * 2,
    children: [
      SetupLead(clone ? 'Downloading your notes' : 'Connecting the vault', detail: name),
      if (error case final error?) ...[
        ErrorAlert(title: 'The repository can’t be used', message: error),
        if (installPage case final page?)
          LinkAction(
            key: const Key('git-install-app'),
            label: 'Install Note Duo on a repository',
            icon: FLucideIcons.externalLink,
            onPress: () => launchUrl(page, mode: LaunchMode.externalApplication),
          ),
        FButton(key: const Key('git-setup-retry'), onPress: onRetry, child: const Text('Try Again')),
      ] else
        ValueListenableBuilder(valueListenable: progress, builder: (_, p, _) => CloneProgress(p)),
    ],
  );
}

/// The last step: the key, when the repository is encrypted and this device doesn't have it;
/// then what was set up, said once.
class SetupDone extends ConsumerWidget {
  const SetupDone({
    super.key,
    required this.clone,
    required this.name,
    required this.request,
    required this.onDone,
  });

  final bool clone;
  final String name;
  final GitVaultRequest request;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    final s = ref.watch(syncStateProvider).value;
    final sync = ref.watch(vaultSyncProvider);
    final status = s == null ? null : encryptionStatusOf(s);
    if (status == EncryptionStatus.locked && sync != null) {
      return Column(
        key: const Key('git-setup-key'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 2,
        children: [
          const SetupLead(
            'This vault is encrypted',
            detail:
                'Enter the 24 words you wrote down when it was encrypted, or import its key file, to '
                'read the notes on this device.',
          ),
          KeyEntry(submitTitle: 'Unlock', onKey: sync.unlock),
          FButton(
            key: const Key('git-setup-later'),
            variant: .ghost,
            onPress: onDone,
            child: const Text('Later'),
          ),
        ],
      );
    }
    final settings = s?.settings;
    return Column(
      key: const Key('git-setup-done'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 2,
      children: [
        Icon(FLucideIcons.circleCheck, size: 40, color: context.theme.colors.primary),
        const SetupLead('Your vault is ready'),
        SettingsSection(
          children: [
            SettingsValue(icon: FLucideIcons.folderGit2, title: 'Repository', value: name),
            if (status != null)
              SettingsValue(
                icon: AppIcons.encrypted,
                title: 'Encryption',
                value: status == EncryptionStatus.on ? 'On' : 'Off',
              ),
            SettingsValue(
              icon: AppIcons.sync,
              title: 'Sync',
              value: settings?.autoSync ?? true ? 'Automatic' : 'By hand',
            ),
            SettingsValue(
              icon: FLucideIcons.user,
              title: 'Changes signed as',
              value: settings?.authorName ?? request.authorName,
            ),
          ],
        ),
        // The first upload, from a vault that has notes. Its room is kept: the button stays put.
        Visibility(
          visible: s?.phase.isBusy ?? false,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: Column(
            key: const Key('git-setup-transfer'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              if (s != null && s.phase.isBusy) ShareBar(s.progress?.fraction) else const ShareBar(0),
              Text(
                s == null ? '' : syncStatusLine(s, DateTime.now()),
                maxLines: 1,
                style: context.text.mutedSm,
              ),
            ],
          ),
        ),
        FButton(
          key: const Key('git-setup-finish'),
          onPress: onDone,
          child: Text(clone ? 'Open the Vault' : 'Done'),
        ),
      ],
    );
  }
}
