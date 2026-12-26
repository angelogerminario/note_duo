import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'key_entry.dart';

/// Entering the key of a vault encrypted elsewhere, a page of the Encryption page and of the sync
/// panel.
class UnlockVault extends ConsumerWidget {
  const UnlockVault({super.key, required this.onBack, required this.onUnlocked});

  final VoidCallback onBack, onUnlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(vaultSyncProvider);
    return KeyedSubtree(
      key: const Key('unlock-vault'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap * 1.5,
        children: [
          PanelTitle('Unlock', onBack: onBack),
          Text(
            'This vault is encrypted. Enter the recovery phrase you wrote down, or import the key file.',
            style: context.text.mutedSm,
          ),
          if (sync != null)
            KeyEntry(
              submitTitle: 'Unlock',
              onKey: (record) async {
                await sync.unlock(record);
                onUnlocked();
              },
            ),
        ],
      ),
    );
  }
}
