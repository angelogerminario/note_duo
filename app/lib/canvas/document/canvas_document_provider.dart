import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../platform/handwriting.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'canvas_document.dart';
import 'ink_reading.dart';

/// The open canvas at a path: one [CanvasDocument] shared by every tab showing it, kept while
/// one does. Null when the file isn't in the vault; it opens when the file appears.
final canvasDocumentProvider = FutureProvider.autoDispose.family<CanvasDocument?, VaultPath>((
  ref,
  path,
) async {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return null;
  final vault = session.vault;
  // A change while the file is read (or decoded) is read again by the document.
  var changed = false;
  final early = vault.changes.where((c) => vaultChangeTouches(c, path)).listen((_) => changed = true);
  final String text;
  try {
    text = await vault.readText(path);
  } on VaultNotFound {
    await early.cancel();
    if (!ref.mounted) return null;
    final appears = vault.changes.where((c) => vaultChangeTouches(c, path)).listen((_) {
      if (ref.mounted) ref.invalidateSelf();
    });
    ref.onDispose(() => unawaited(appears.cancel()));
    return null;
  }
  final doc = await decodeCanvasText(text);
  unawaited(early.cancel());
  if (!ref.mounted) return null;
  final document = CanvasDocument(vault: vault, path: path, text: text, doc: doc, readOnly: session.readOnly);
  if (changed) unawaited(document.reload());
  final removeDocument = session.addDocument(document);
  keepUntilSaved(ref, document, (path) => '“${path.stem}”');
  // Its handwriting read on a device that can.
  final reading = InkReading(document, ref.read(handwritingReaderProvider));
  ref.onDispose(() {
    reading.dispose();
    removeDocument();
    session.keepOpenFor(document.close());
    document.dispose();
  });
  keepWhileInATab(ref, path);
  return document;
}, retry: (_, _) => null);
