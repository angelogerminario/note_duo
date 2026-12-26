import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'sync_words.dart';

/// The sync panel's "Not Uploaded Yet": every file the next upload changes, the notes being
/// edited too.
class SyncUploadsPage extends ConsumerWidget {
  const SyncUploadsPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncStateProvider).value;
    return Column(
      key: const Key('sync-uploads-page'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 2,
      children: [
        PanelTitle('Not Uploaded Yet', onBack: onBack),
        if (s != null)
          SettingsSection(
            footer: waitingCount(s) == 0
                ? 'Everything is uploaded.'
                : 'Changes upload at the next sync. The list shows the first 50 files.',
            children: [
              if (s.pendingChanges.isEmpty && s.unpushedCount > 0)
                SettingsText(
                  icon: FLucideIcons.circleArrowUp,
                  text:
                      '${s.unpushedCount} saved ${s.unpushedCount == 1 ? 'change' : 'changes'} not uploaded yet',
                ),
              for (final c in s.pendingChanges.take(50))
                SettingsText(
                  icon: switch (c.kind) {
                    GitChangeKind.added => FLucideIcons.circlePlus,
                    GitChangeKind.deleted => FLucideIcons.circleMinus,
                    GitChangeKind.modified => FLucideIcons.pencil,
                  },
                  text: c.path,
                ),
            ],
          ),
      ],
    );
  }
}

/// The sync panel's "History": the latest changes, by device; Recently Deleted ([onDeleted]).
class SyncHistoryPage extends ConsumerWidget {
  const SyncHistoryPage({super.key, required this.onBack, required this.onDeleted});

  final VoidCallback onBack, onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncStateProvider).value;
    final now = DateTime.now();
    return Column(
      key: const Key('sync-history-page'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 2,
      children: [
        PanelTitle('History', onBack: onBack),
        SettingsSection(
          children: [
            SettingsLink(
              key: const Key('sync-recently-deleted'),
              icon: AppIcons.delete,
              title: 'Recently Deleted',
              onPressed: onDeleted,
            ),
          ],
        ),
        if (s != null)
          SettingsSection(
            title: 'Recent Changes',
            footer: [
              if (s.recentCommits.isEmpty) 'No changes yet',
              if (s.isShallow) 'Older history wasn’t downloaded.',
            ].join(' ').nullIfEmpty,
            children: [
              for (final c in s.recentCommits.take(15))
                SettingsText(
                  text: c.summary,
                  maxLines: 2,
                  detail: '${c.device ?? c.authorName} · ${relativeTime(c.date, now)}',
                ),
            ],
          ),
      ],
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
