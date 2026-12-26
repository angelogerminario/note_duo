import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'conflict_resolver.dart';

/// Above a note that has a conflict copy: changed here and on the other device; Resolve opens its
/// two versions. Nothing otherwise.
class NoteConflictBanner extends ConsumerWidget {
  const NoteConflictBanner({super.key, required this.path});

  /// The note's vault path.
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conflicts = ref.watch(syncStateProvider.select((s) => s.value?.conflicts));
    final conflict = conflicts?.where((c) => c.notePath == path).firstOrNull;
    if (conflict == null) return const SizedBox.shrink();
    final pad = context.tokens.padding;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, pad / 2, pad, 0),
      child: FAlert(
        key: const Key('note-conflict-banner'),
        icon: const Icon(FLucideIcons.fileWarning),
        title: Text('Also changed on ${conflict.device}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: context.tokens.gap,
          children: [
            const Text(
              'This is your version. The other one is saved as a copy.',
              style: TextStyle(height: 1.4),
            ),
            FButton(
              key: const Key('note-conflict-resolve'),
              variant: .outline,
              size: .sm,
              mainAxisSize: .min,
              onPress: () => openConflict(context, conflict),
              child: const Text('Resolve…'),
            ),
          ],
        ),
      ),
    );
  }
}
