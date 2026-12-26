import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../services/services.dart';

/// Whether this session has asked about PDF encryption in the open vault (once a vault).
final pdfEncryptionAskedProvider = NotifierProvider<PdfEncryptionAsked, bool>(PdfEncryptionAsked.new);

class PdfEncryptionAsked extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(openVaultProvider.select((s) => s.value?.vault));
    return false;
  }

  void asked() => state = true;
}

/// The `vault.json` key that keeps a git vault's PDFs encrypted, and its value.
const pdfsKey = 'pdfs', pdfsEncrypted = 'encrypted';

/// The first stroke on a PDF in a git vault encrypted before PDFs were left out of it
/// (docs/formats/PDF.md "Git and encryption") asks, once: Stop Encrypting PDFs (the
/// attributes' PDF lines, committed) or Keep Them Encrypted (written in `vault.json`, not asked
/// again). Neither: asked again next session.
Future<void> askAboutPdfEncryption(BuildContext context, WidgetRef ref) async {
  if (ref.read(pdfEncryptionAskedProvider)) return;
  ref.read(pdfEncryptionAskedProvider.notifier).asked();
  final sync = ref.read(vaultSyncProvider), config = ref.read(vaultConfigProvider);
  if (sync == null || config == null || config.extra[pdfsKey] == pdfsEncrypted) return;
  if (!await sync.encryptsPdfs() || !context.mounted) return;
  final stop = await showAppDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      key: const Key('pdf-encryption'),
      title: const Text('PDFs Are Encrypted in This Vault'),
      body: const Text(
        'Each time you write on an encrypted PDF, the repository stores the whole file again and '
        'grows fast. Without encryption, a save adds only the ink, but anyone with the '
        'repository can read the vault’s PDFs.',
      ),
      actions: [
        DialogButton(
          key: const Key('pdf-encryption-keep'),
          label: 'Keep Them Encrypted',
          onPress: () => Navigator.of(context).pop(false),
        ),
        DialogButton(
          key: const Key('pdf-encryption-stop'),
          label: 'Stop Encrypting PDFs',
          primary: true,
          onPress: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  if (stop == true) {
    await sync.stopEncryptingPdfs();
  } else if (stop == false) {
    await ref
        .read(vaultConfigProvider.notifier)
        .change((c) => VaultConfig.fromJson({...c.toJson(), pdfsKey: pdfsEncrypted}));
  }
}
