import 'dart:async';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';

import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'note_document.dart';

/// Notes from this many UTF-16 code units are split in a worker isolate when they open (2 ms
/// for 2k lines AOT, but a big note shouldn't cost the UI a frame).
const int splitInIsolateFrom = 32 * 1024;

/// The open note at a path (internal PLAN §5.4): one [NoteDocument] shared by every tab showing it,
/// kept while one does (its undo history survives switching tabs) and saved when it goes.
/// Null when the note isn't in the vault (deleted, or moved by someone else while its tab was
/// closed); it opens when the file appears.
final noteDocumentProvider = FutureProvider.autoDispose.family<NoteDocument?, VaultPath>((ref, path) async {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return null;
  final vault = session.vault;
  // A change while the file is read (or split) is read again by the document.
  var changed = false;
  final early = vault.changes.where((c) => vaultChangeTouches(c, path)).listen((_) => changed = true);
  final String text;
  final List<SourceBlock>? blocks;
  try {
    text = await vault.readText(path);
    blocks = text.length < splitInIsolateFrom ? null : await _splitInIsolate(text);
  } on VaultNotFound {
    // Opens when it appears (created again, or moved back). `early` is cancelled below, not
    // awaited: nothing waits on it (and fake time in widget tests never completes it).
    if (!ref.mounted) return null;
    final appears = vault.changes.where((c) => vaultChangeTouches(c, path)).listen((_) {
      if (ref.mounted) ref.invalidateSelf();
    });
    ref.onDispose(() => unawaited(appears.cancel()));
    return null;
  } finally {
    unawaited(early.cancel());
  }
  if (!ref.mounted) return null;
  final document = NoteDocument(
    vault: vault,
    path: path,
    text: text,
    blocks: blocks,
    readOnly: session.readOnly,
  );
  if (changed) unawaited(document.reload());
  final removeDocument = session.addDocument(document);
  keepUntilSaved(ref, document, (path) => '“${path.stem}”');
  ref.onDispose(() {
    removeDocument();
    session.keepOpenFor(document.close());
    document.dispose();
  });
  keepWhileInATab(ref, path);
  return document;
}, retry: (_, _) => null);

/// Out of the provider's body: a closure there would take its whole scope to the isolate
/// (the change subscription can't be sent), not only the text.
Future<List<SourceBlock>> _splitInIsolate(String text) => Isolate.run(() => splitBlocks(text));
