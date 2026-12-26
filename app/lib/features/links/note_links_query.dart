import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../../services/services.dart';

/// A note written to from this one, once per target, with where it resolves (null: no such
/// note yet).
typedef OutgoingLink = ({WikiTarget target, VaultPath? resolved});

/// What links a note has (internal PARITY M22): the notes linking to it, those naming it without a
/// link, and the ones it links to.
final class NoteLinks {
  const NoteLinks({this.backlinks = const [], this.mentions = const [], this.outgoing = const []});

  final List<Backlink> backlinks;
  final List<UnlinkedMention> mentions;
  final List<OutgoingLink> outgoing;

  static const none = NoteLinks();

  @override
  bool operator ==(Object other) =>
      other is NoteLinks &&
      listEquals(other.backlinks, backlinks) &&
      listEquals(other.mentions, mentions) &&
      listEquals(other.outgoing, outgoing);

  @override
  int get hashCode => Object.hash(backlinks.length, mentions.length, outgoing.length);
}

/// A note's links, asked again as the index changes.
final noteLinksProvider = StreamProvider.autoDispose.family<NoteLinks, VaultPath>((ref, path) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(NoteLinks.none);
  return watchIndex(ref, session.index, (index) => linksOf(index, path), NoteLinks.none);
});

Future<NoteLinks> linksOf(IndexRunner index, VaultPath path) async {
  final (backlinks, mentions, links) = await (
    index.backlinks(path),
    index.unlinkedMentions(path),
    index.outgoingLinks(path),
  ).wait;
  // Self-links (`[[#Heading]]`) stay out; a target written twice is listed once.
  final seen = <String>{};
  final targets = [
    for (final l in links)
      if (l.target.target.isNotEmpty && seen.add(l.target.target.toLowerCase())) l.target,
  ];
  final resolved = await [for (final t in targets) index.resolve(t.target, from: path)].wait;
  return NoteLinks(
    backlinks: backlinks,
    mentions: mentions,
    outgoing: [for (final (i, t) in targets.indexed) (target: t, resolved: resolved[i])],
  );
}

/// [items] by their source note, in their order.
List<(VaultPath, List<T>)> bySource<T>(List<T> items, VaultPath Function(T) source) {
  final groups = <VaultPath, List<T>>{};
  for (final item in items) {
    (groups[source(item)] ??= []).add(item);
  }
  return [for (final e in groups.entries) (e.key, e.value)];
}
