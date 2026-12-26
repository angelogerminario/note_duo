import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show inlinePlainText;
import 'package:super_sliver_list/super_sliver_list.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart' show UnlinkedMention;

import '../../design/design.dart';
import '../../editor/document/note_document_provider.dart';
import '../../editor/model/editor_link.dart';
import '../../editor/note_links.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'link_mention.dart';
import 'note_links_query.dart';

/// The open note's links (internal PARITY M22; Obsidian's backlinks and outgoing links panes; forui's
/// look, internal FORUI L9): the notes linking here, a card each (title, folder, the lines around
/// its links; a line opens the note at its link); the notes naming it without a link; the
/// notes it links to (one not created yet is muted; a tap creates it, as a link in
/// the note does). [onOpened] follows a tap (a compact window shows the page again).
class LinksPanel extends ConsumerWidget {
  const LinksPanel({super.key, required this.path, this.onOpened});

  final VaultPath path;
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final links = ref.watch(noteLinksProvider(path)).value;
    if (links == null) return const SizedBox.shrink();
    final canWrite = ref.watch(noteActionsProvider)?.canWrite ?? false;
    final container = ProviderScope.containerOf(context, listen: false);
    void open(VaultPath note, [int? at]) {
      unawaited(openNoteAt(container, note, at, from: NoteDestination(path)));
      onOpened?.call();
    }

    // Rows made as they come into view: a note may have hundreds of links.
    final rows = <Widget Function(BuildContext)>[
      ..._section(
        key: const Key('links-backlinks'),
        title: 'Backlinks',
        count: links.backlinks.length,
        empty: 'No notes link here',
        rows: [
          for (final (source, items) in bySource(links.backlinks, (b) => b.source))
            (_) => _SourceCard(
              source: source,
              title: items.first.sourceTitle,
              onTitle: () => open(source),
              lines: [
                for (final b in items)
                  (text: _words(b.context), onPress: () => open(source, b.link.range.start), onLink: null),
              ],
            ),
        ],
      ),
      ..._section(
        key: const Key('links-mentions'),
        title: 'Unlinked mentions',
        count: links.mentions.length,
        empty: 'No unlinked mentions',
        rows: [
          for (final (source, items) in bySource(links.mentions, (m) => m.source))
            (_) => _SourceCard(
              source: source,
              title: source.stem,
              onTitle: () => open(source),
              lines: [
                for (final m in items)
                  (
                    text: _words(m.context),
                    onPress: () => open(source),
                    onLink: canWrite ? () => _link(context, container, m) : null,
                  ),
              ],
            ),
        ],
      ),
      ..._section(
        key: const Key('links-outgoing'),
        title: 'Outgoing links',
        count: links.outgoing.length,
        empty: 'No outgoing links',
        last: true,
        rows: [
          for (final o in links.outgoing)
            (_) => _OutgoingRow(
              link: o,
              onPressed: () {
                unawaited(WorkspaceLinks(container, path).open(WikiLinkTarget(o.target)));
                onOpened?.call();
              },
            ),
        ],
      ),
    ];
    return KeptScroll(
      id: 'links-panel ${path.value}',
      builder: (context, scroll) => SuperListView.builder(
        key: const Key('links-panel'),
        controller: scroll,
        padding: EdgeInsets.only(bottom: sideListEnd(context, context.tokens.padding)),
        itemCount: rows.length,
        itemBuilder: (context, i) => rows[i](context),
      ),
    );
  }

  /// A section: its title and count, then its rows (or what it would hold, muted), a gap under each
  /// and a wider one after the section, unless it is the [last].
  static List<Widget Function(BuildContext)> _section({
    required Key key,
    required String title,
    required int count,
    required String empty,
    required List<Widget Function(BuildContext)> rows,
    bool last = false,
  }) {
    final parts = <Widget Function(BuildContext)>[
      (context) => Row(
        key: key,
        children: [
          Expanded(child: Text(title, style: context.text.sm.semiBold)),
          if (count > 0) Text('$count', style: context.text.mutedSm),
        ],
      ),
      if (rows.isEmpty) (context) => Text(empty, style: context.text.mutedSm) else ...rows,
    ];
    return [
      for (final (i, part) in parts.indexed)
        (context) {
          final gap = context.tokens.gap, end = i == parts.length - 1;
          return Padding(
            padding: EdgeInsets.only(bottom: !end ? gap : (last ? 0 : gap * 2)),
            child: part(context),
          );
        },
    ];
  }

  /// Links [mention] here; says so when it can't.
  Future<void> _link(BuildContext context, ProviderContainer container, UnlinkedMention mention) async {
    if (await linkMention(container, mention, path) || !context.mounted) return;
    await showMessage(
      context,
      key: const Key('link-mention-failed'),
      title: 'Couldn’t link it',
      message:
          'Couldn’t add the link. The text in “${mention.source.stem}” is in code or a link, or '
          'the note has changed.',
    );
  }
}

/// A line of a note as it reads: its Markdown gone, a link by the words it shows.
String _words(String line) => inlinePlainText(line, 0, line.length);

/// A line of a source card: the text around a link or a mention, a tap opens the note there;
/// a mention's "Link" (`onLink`) links it.
typedef _Line = ({String text, VoidCallback onPress, VoidCallback? onLink});

/// Opens [path] in this tab and, with [at], puts the caret there with its block at the top;
/// [from]: the note whose panel it was opened from (internal 1218).
Future<void> openNoteAt(ProviderContainer container, VaultPath path, int? at, {Destination? from}) async {
  container.read(workspaceProvider.notifier).open(NoteDestination(path), from: from);
  if (at == null) return;
  await WidgetsBinding.instance.endOfFrame; // the tab's page now holds the note open
  final document = await container.read(noteDocumentProvider(path).future);
  document?.reveal(at);
}

/// A source note as a card: its title and folder, a tap opens it; then its lines (the text around
/// each link or mention), a tap opens the note there.
class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.source, required this.title, required this.onTitle, required this.lines});

  final VaultPath source;
  final String title;
  final VoidCallback onTitle;
  final List<_Line> lines;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final folder = source.parent;
    return FCard(
      child: Padding(
        padding: EdgeInsets.all(gap / 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FButton(
              variant: .ghost,
              mainAxisAlignment: .start,
              onPress: onTitle,
              child: Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.sm.semiBold,
                    ),
                    if (folder != null && !folder.isRoot)
                      Text(
                        folder.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.mutedXs,
                      ),
                  ],
                ),
              ),
            ),
            for (final line in lines)
              Row(
                spacing: gap / 2,
                children: [
                  Expanded(
                    child: FButton(
                      variant: .ghost,
                      size: .sm,
                      mainAxisAlignment: .start,
                      onPress: line.onPress,
                      // forui's button text has a line height of 1: a wrapped line needs more.
                      child: Expanded(
                        child: Text(
                          line.text.trim(),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(height: 1.4),
                        ),
                      ),
                    ),
                  ),
                  if (line.onLink case final onLink?)
                    FButton(
                      key: const Key('link-mention'),
                      variant: .outline,
                      size: .xs,
                      onPress: onLink,
                      child: const Text('Link'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A note this one links to: its kind and name (and heading); muted with a "new file" icon
/// when it isn't created yet.
class _OutgoingRow extends StatelessWidget {
  const _OutgoingRow({required this.link, required this.onPressed});

  final OutgoingLink link;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final resolved = link.resolved;
    final target = link.target;
    final name = switch (resolved) {
      null => target.target,
      _ when resolved.kind == VaultItemKind.note => resolved.stem,
      _ => resolved.name,
    };
    final shown = [name, ?target.heading].join(' › ');
    final muted = context.theme.colors.mutedForeground;
    return FButton(
      key: ValueKey('outgoing-${target.target}'),
      variant: .ghost,
      mainAxisAlignment: .start,
      prefix: Icon(resolved == null ? FLucideIcons.filePlus : pathIcon(context, resolved), color: muted),
      onPress: onPressed,
      child: Expanded(
        child: Text(
          shown,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: resolved == null ? TextStyle(color: muted) : null,
        ),
      ),
    );
  }
}
