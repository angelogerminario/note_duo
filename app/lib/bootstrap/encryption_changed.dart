import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/vaults/vault_switcher.dart';
import '../services/services.dart';
import 'gate_page.dart';

/// The vault's folder says something else about its encryption than this device remembers: which of the
/// two holds, or another vault. Nothing is written before the answer (internal 1932).
class EncryptionChangedScreen extends ConsumerStatefulWidget {
  const EncryptionChangedScreen({super.key, required this.changed});

  final VaultEncryptionChanged changed;

  @override
  ConsumerState<EncryptionChangedScreen> createState() => _EncryptionChangedScreenState();
}

class _EncryptionChangedScreenState extends ConsumerState<EncryptionChangedScreen> with BusyState {
  void _answer({required bool keep}) => unawaited(
    runBusy(
      () => ref.read(openVaultProvider.notifier).settleEncryption(keep: keep),
      describe: describeVaultError,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final name = ref.watch(vaultRegistryProvider).value?.current?.name ?? 'This vault';
    final otherKey = widget.changed.otherKey;
    return GatePage(
      children: [
        Text(
          otherKey ? '“$name” has another encryption key' : 'Encryption of “$name” was turned off',
          key: const Key('vault-encryption-changed'),
          style: context.text.title,
        ),
        SizedBox(height: gap),
        Text(
          otherKey
              ? 'It was changed outside this device. If you didn’t do it, keep the old key.'
              : 'It was changed outside this device. If you didn’t do it, keep the vault encrypted.',
          style: context.text.mutedSm.copyWith(height: 1.4),
        ),
        SizedBox(height: gap * 2),
        FButton(
          key: const Key('encryption-changed-keep'),
          prefix: const Icon(AppIcons.encrypted),
          onPress: busy ? null : () => _answer(keep: true),
          child: Text(otherKey ? 'Keep the Old Key' : 'Keep Encrypted'),
        ),
        SizedBox(height: gap),
        FButton(
          key: const Key('encryption-changed-accept'),
          variant: .outline,
          onPress: busy ? null : () => _answer(keep: false),
          child: Text(otherKey ? 'Use the New Key' : 'Open Without Encryption'),
        ),
        if (problem case final error?) ...[
          SizedBox(height: gap * 1.5),
          ErrorAlert(title: 'The vault didn’t open', message: error),
        ],
        SizedBox(height: gap * 3),
        const VaultSwitcher(),
      ],
    );
  }
}
