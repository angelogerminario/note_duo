import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show SourceRange;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../../editor/note_links.dart';
import '../../services/services.dart';

/// Links [mention] to the note at [target] (Obsidian's "Link" on an unlinked mention): its
/// words become `[[Target]]`, or `[[Target|words]]` when they read otherwise (an alias,
/// another case). Written through the mentioning note's open document when it has one (a
/// change from elsewhere: tinted where it landed), else to its file; the index then lists it
/// as a backlink. False when it can't: the note changed around it since the index read it,
/// its words are in code or a link, or the vault is read-only.
Future<bool> linkMention(ProviderContainer container, UnlinkedMention mention, VaultPath target) async {
  final session = container.read(openVaultProvider).value;
  if (session == null || container.read(noteActionsProvider)?.canWrite != true) return false;
  final source = mention.source;
  try {
    final text = session.documents.openText(source) ?? await session.vault.readText(source);
    final SourceRange? range = mentionInSource(text, mention);
    if (range == null) return false;
    final link = mentionLink(await WorkspaceLinks(container, source).linkTextOf(target), range.of(text));
    final linked = text.replaceRange(range.start, range.end, link);
    if (!await session.documents.replaceOpenText(source, linked)) {
      await session.vault.writeText(source, linked);
    }
    return true;
  } on VaultException {
    return false;
  }
}
