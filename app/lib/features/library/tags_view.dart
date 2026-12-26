import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_index/vault_index.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'file_tree.dart';

/// The open vault's tags as a tree with counts, asked again as the index changes; empty while no vault
/// is open.
final tagTreeProvider = StreamProvider.autoDispose<List<TagNode>>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(const []);
  return watchIndex(ref, session.index, (index) async => buildTagTree(await index.allTags()), const []);
});

/// How many tags the Tags section shows before "Show all".
const shortTagCount = 12;

/// Every tag of [tags], a nested one after its parent.
List<TagNode> flatTags(List<TagNode> tags) => [
  for (final n in tags) ...[n, ...flatTags(n.children)],
];

/// The tags the section shows at first: the [shortTagCount] most used top ones, their nested
/// tags' use counted, most used first (used as much: by name). Nested tags are left out (their
/// parent's page has their notes), but [open], the tag on the page, is always there.
List<TagNode> shortTags(List<TagNode> tags, {String? open}) {
  int use(TagNode n) => n.children.fold(n.count ?? 0, (sum, c) => sum + use(c));
  final byUse = tags.indexed.toList()
    ..sort((a, b) {
      final c = use(b.$2).compareTo(use(a.$2));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final short = [for (final (_, n) in byUse.take(shortTagCount)) n];
  if (open == null || short.any((n) => n.tag == open)) return short;
  return [...short, ...flatTags(tags).where((n) => n.tag == open)];
}

/// Whether the Tags section shows every tag, while this vault is open (a page left and come back
/// to finds it as it was).
final allTagsShownProvider = NotifierProvider<AllTagsShown, bool>(AllTagsShown.new);

class AllTagsShown extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(openVaultProvider.select((s) => s.value?.record.id));
    return false;
  }

  void toggle() => state = !state;
}

/// The sidebar's Tags section (internal FORUI L5, internal 255): tags as badges, no numbers, the active
/// tab's filled. A vault with many shows its most used ones ([shortTags]) and a pill that shows
/// all of them, a nested one by its whole name (`#area/sub`) after its parent, or fewer again. A
/// tap opens the tag's page (its notes, nested tags' included) in the active tab. [folded]: none;
/// the badges fade and shrink away, then give their room back (and come back the other way).
class TagsSliver extends ConsumerWidget {
  const TagsSliver({super.key, required this.tags, this.selected, this.folded = false, this.grouped = false});

  final List<TagNode> tags;

  /// The active tab's page: its tag is marked.
  final Destination? selected;
  final bool folded;

  /// In a group of a page (a phone's Home): room around the badges.
  final bool grouped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final every = flatTags(tags), many = every.length > shortTagCount;
    final all = !many || ref.watch(allTagsShownProvider);
    final open = switch (selected) {
      TagDestination(:final tag) => tag,
      _ => null,
    };
    final nodes = all ? every : shortTags(tags, open: open);
    final item = context.theme.sidebarStyle.groupStyle.itemStyle;
    final gap = context.tokens.gap / 2;
    final side = item.padding.resolve(Directionality.of(context)).left;
    return SliverToBoxAdapter(
      child: MorphPresence(
        visible: !folded,
        makesRoom: true,
        child: Padding(
          padding: grouped
              ? EdgeInsets.symmetric(horizontal: side, vertical: gap * 3)
              : EdgeInsetsDirectional.only(start: side),
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final (i, node) in nodes.indexed)
                MorphItem(
                  key: ValueKey(node.tag),
                  index: i,
                  child: _TagBadge(
                    key: ValueKey('sidebar-tag-${node.tag}'),
                    node: node,
                    selected: open == node.tag,
                    onPress: () => ref.read(workspaceProvider.notifier).open(TagDestination(node.tag)),
                  ),
                ),
              if (many)
                MorphItem(
                  key: const ValueKey('all'),
                  index: nodes.length,
                  child: _AllTags(
                    key: const Key('sidebar-tags-all'),
                    all: all,
                    count: every.length,
                    onPress: ref.read(allTagsShownProvider.notifier).toggle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pill after the tags: "Show All 43" and a chevron down, or "Show Less" and one up.
class _AllTags extends StatelessWidget {
  const _AllTags({super.key, required this.all, required this.count, required this.onPress});

  final bool all;
  final int count;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => FTappable(
    semanticsExpanded: all,
    onPress: onPress,
    child: FBadge(
      variant: .outline,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.tokens.gap / 2,
        children: [
          Text(all ? 'Show Less' : 'Show All $count', maxLines: 1),
          Icon(all ? FLucideIcons.chevronUp : FLucideIcons.chevronDown, size: 12 * context.tokens.scaling),
        ],
      ),
    ),
  );
}

/// A tag's badge: its whole name.
class _TagBadge extends StatelessWidget {
  const _TagBadge({super.key, required this.node, required this.selected, required this.onPress});

  final TagNode node;
  final bool selected;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => FTappable(
    selected: selected,
    onPress: onPress,
    child: FBadge(variant: selected ? .primary : .secondary, child: Text('#${node.tag}', maxLines: 1)),
  );
}
