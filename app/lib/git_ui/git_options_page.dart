import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'git_words.dart';
import 'sync_card.dart' show askReset;

/// The sync panel's "Options": when it syncs, the name on each change, the branch, Reset
/// to Remote and Stop Syncing. Names are saved when the page closes or on Return; switches
/// at once. [onStopped] runs once the vault stopped syncing (it reopened as a vault of
/// this device only).
class GitOptionsPage extends ConsumerStatefulWidget {
  const GitOptionsPage({super.key, required this.onBack, required this.onStopped});

  final VoidCallback onBack, onStopped;

  @override
  ConsumerState<GitOptionsPage> createState() => _GitOptionsPageState();
}

class _GitOptionsPageState extends ConsumerState<GitOptionsPage> with BusyState {
  /// Kept: the page saves the names as it closes, when `ref` can't be used any more.
  late final VaultSync? _sync = ref.read(vaultSyncProvider);
  late final GitVaultSettings? _initial = _sync?.state.settings;
  late final _device = TextEditingController(text: _initial?.deviceName);
  late final _author = TextEditingController(text: _initial?.authorName);
  late final _email = TextEditingController(text: _initial?.authorEmail);

  /// Stopped: the vault isn't a git vault any more (nothing to save on close).
  var _stopped = false;

  @override
  void dispose() {
    _saveNames();
    for (final c in [_device, _author, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  void _saveNames() {
    final sync = _sync;
    if (sync == null || _stopped) return;
    final s = sync.state.settings;
    String keep(TextEditingController c, String old) => c.text.trim().isEmpty ? old : c.text.trim();
    _update(
      s.copyWith(
        deviceName: keep(_device, s.deviceName),
        authorName: keep(_author, s.authorName),
        authorEmail: _email.text.trim(),
      ),
    );
  }

  void _update(GitVaultSettings next) {
    final sync = _sync;
    if (sync != null && next != sync.state.settings) {
      unawaited(sync.updateSettings(next).catchError(_failed));
    }
  }

  void _failed(Object e) {
    if (mounted) setState(() => problem = describeGitError(e));
  }

  Future<void> _work(Future<void> Function() body) => runBusy(body, describe: describeGitError);

  Future<void> _reset(VaultSync sync) async {
    if (await askReset(context, id: 'git-reset') && mounted) await _work(sync.resetToRemote);
  }

  Future<void> _stop() async {
    final sure = await askConfirm(
      context,
      id: 'git-disconnect',
      title: 'Stop syncing this vault?',
      message:
          'The notes stay on this device, but their history here is deleted. The repository '
          'doesn’t change.',
      action: 'Stop Syncing',
      destructive: true,
    );
    if (sure && mounted) await _disconnect();
  }

  Future<void> _disconnect() => _work(() async {
    _saveNames();
    _stopped = true;
    try {
      await ref.read(openVaultProvider.notifier).disconnectGit();
    } on Object {
      _stopped = false;
      rethrow;
    }
    widget.onStopped();
  });

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final sync = _sync;
    final s = ref.watch(syncStateProvider).value?.settings;
    if (sync == null || s == null) return PanelTitle('Options', onBack: widget.onBack);
    Widget field(String key, String label, TextEditingController c, IconData icon, {String? hint}) =>
        FTextField(
          key: Key(key),
          control: .managed(controller: c),
          label: Text(label),
          hint: hint,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          onSubmit: (_) => _saveNames(),
          prefixBuilder: (context, style, variants) =>
              FTextField.prefixIconBuilder(context, style, variants, Icon(icon)),
        );
    return Column(
      key: const Key('git-options-page'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 3,
      children: [
        PanelTitle('Options', onBack: widget.onBack),
        SettingsSection(
          title: 'When to Sync',
          footer:
              'Saves ${s.commitDelay} seconds after you stop typing. Syncs every ${s.checkInterval} '
              'seconds.',
          children: [
            SettingsSwitch(
              switchKey: const Key('git-auto-sync'),
              icon: AppIcons.sync,
              title: 'Sync Automatically',
              value: s.autoSync,
              onChanged: (v) => _update(s.copyWith(autoSync: v)),
            ),
            SettingsSwitch(
              switchKey: const Key('git-cellular'),
              icon: FLucideIcons.signal,
              title: 'Use Mobile Data',
              value: s.syncOnCellular,
              onChanged: (v) => _update(s.copyWith(syncOnCellular: v)),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap * 1.5,
          children: [
            Text('Your Name on Changes', style: context.text.sm.semiBold),
            field('git-author-name', 'Name', _author, FLucideIcons.user, hint: 'Name'),
            field('git-author-email', 'Email', _email, FLucideIcons.mail, hint: 'Email'),
            field(
              'git-device-name',
              'This device',
              _device,
              FLucideIcons.smartphone,
              hint: defaultDeviceName,
            ),
            Text(
              'Your changes are saved with this name and email. The device name shows in the history '
              'and in conflict copies.',
              style: context.text.mutedXs,
            ),
          ],
        ),
        SettingsSection(
          title: 'Advanced',
          footer:
              'Reset makes this vault match the repository. Files that differ are copied to the '
              'vault’s trash first (“Before reset”).',
          children: [SettingsValue(icon: FLucideIcons.gitBranch, title: 'Branch', value: s.branch)],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap * 1.5,
          children: [
              FButton(
                key: const Key('git-reset'),
                variant: .destructive,
                prefix: busy ? const ButtonSpinner() : null,
                onPress: busy ? null : () => _reset(sync),
                child: const Text('Reset to Remote…'),
              ),
              FButton(
                key: const Key('git-disconnect'),
                variant: .destructive,
                prefix: const Icon(FLucideIcons.unplug),
                onPress: busy ? null : _stop,
                child: const Text('Stop Syncing…'),
              ),
          ],
        ),
        if (problem case final error?) ErrorAlert(title: 'Couldn’t complete that', message: error),
      ],
    );
  }
}
