import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'git_words.dart';

/// Files deleted from the vault that the history still has, a page of the sync panel: when and
/// where each was deleted, and Restore — back at its path, or "Name (restored)" when something is
/// there now.
class RecentlyDeleted extends ConsumerStatefulWidget {
  const RecentlyDeleted({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<RecentlyDeleted> createState() => _RecentlyDeletedState();
}

class _RecentlyDeletedState extends ConsumerState<RecentlyDeleted> {
  late final VaultSync? _sync = ref.read(vaultSyncProvider);
  List<DeletedFile>? _files;
  final _restored = <String, String>{};
  final _busy = <String>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final files = await _sync?.deletedFiles() ?? const <DeletedFile>[];
      if (mounted) setState(() => _files = files);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _files = const [];
          _error = describeGitError(e);
        });
      }
    }
  }

  Future<void> _restore(VaultSync sync, DeletedFile file) async {
    setState(() {
      _busy.add(file.path);
      _error = null;
    });
    try {
      final at = await sync.restoreDeleted(file);
      if (mounted) setState(() => _restored[file.path] = at);
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeGitError(e));
    } finally {
      if (mounted) setState(() => _busy.remove(file.path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = _sync;
    final files = _files;
    final now = DateTime.now();
    return KeyedSubtree(
      key: const Key('recently-deleted'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap * 1.5,
        children: [
          PanelTitle('Recently Deleted', onBack: widget.onBack),
          if (_error case final error?) ErrorAlert(title: 'That didn’t work', message: error),
          if (files == null || sync == null)
            const Row(children: [ButtonSpinner()])
          else if (files.isEmpty)
            Text('Nothing was deleted recently', style: context.text.mutedSm)
          else
            SettingsSection(
              children: [
                for (final file in files)
                  SettingsText(
                    key: Key('deleted-${file.path}'),
                    icon: FLucideIcons.fileX,
                    text: file.path,
                    detail: switch (_restored[file.path]) {
                      final at? when at == file.path => 'Restored',
                      final at? => 'Restored as “$at”',
                      null =>
                        'Deleted ${relativeTime(file.deletedIn.date.toLocal(), now)} on '
                            '${file.deletedIn.device ?? file.deletedIn.authorName}',
                    },
                    trailing: _restored.containsKey(file.path)
                        ? const Icon(FLucideIcons.circleCheck)
                        : FButton(
                            key: Key('deleted-restore-${file.path}'),
                            variant: .outline,
                            size: .sm,
                            mainAxisSize: .min,
                            prefix: _busy.contains(file.path) ? const ButtonSpinner() : null,
                            onPress: _busy.contains(file.path) ? null : () => _restore(sync, file),
                            child: const Text('Restore'),
                          ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
