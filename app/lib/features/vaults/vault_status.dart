import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_index/vault_index.dart' show IndexProgress;

import '../../design/design.dart';
import '../../services/services.dart';

/// The open vault's status at the foot of Home (no name, the sidebar shows it): where it
/// is, read-only or not, and its index (scan progress, then how many files it holds), quiet
/// under a line.
class VaultStatus extends ConsumerWidget {
  const VaultStatus({super.key, required this.session});

  final VaultSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    final muted = context.text.mutedXs;
    final record = session.record;
    final progress = ref.watch(indexProgressProvider).value ?? IndexProgress.idle;
    final contents = ref.watch(vaultContentsProvider).value;
    return Column(
      key: const Key('vault-status'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        const Rule(),
        Row(
          spacing: gap,
          children: [
            Icon(vaultIcon(record.kind), size: 14 * context.tokens.scaling, color: muted.color),
            Flexible(
              child: Text(vaultPlace(record), maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
            ),
            if (session.readOnly) const ReadOnlyBadge(),
          ],
        ),
        if (progress.isIdle)
          Text(
            key: const Key('vault-indexed'),
            contents == null ? 'Reading files…' : contentsWords(contents.notes, contents.files),
            style: muted,
          )
        else ...[
          Text('Reading ${progress.done} of ${progress.total} files…', style: muted),
          FDeterminateProgress(value: progress.total == 0 ? 0 : progress.done / progress.total),
        ],
      ],
    );
  }
}
