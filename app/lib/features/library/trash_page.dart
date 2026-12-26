import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'trash.dart';

/// The Trash's page: what was deleted from the vault, the latest first, each with where it was,
/// when it was deleted and Put Back. Emptying it is in the page's ⋯ (`emptyTrashItems`). Scrolls with [controller],
/// which the tab owns.
class TrashPage extends ConsumerWidget {
  const TrashPage({super.key, required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = context.tokens.padding;
    final place = pageNamePlace(context), row = place.side - pad / 2;
    final insets = MediaQuery.paddingOf(context);
    final trashed = ref.watch(trashedProvider);
    final canWrite = ref.watch(noteActionsProvider.select((a) => a?.canWrite ?? false));
    Widget words(String text) => SliverToBoxAdapter(
      child: PageColumn(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: pad / 2),
          child: Text(text, style: context.text.mutedNote),
        ),
      ),
    );
    final items = trashed.value;
    return CustomScrollView(
      key: const Key('trash-page'),
      controller: controller,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(place.side, place.top + insets.top, place.side, 0),
          sliver: SliverToBoxAdapter(
            child: PageColumn(
              child: Text('Trash', key: const Key('trash-title'), style: pageNameStyle(context)),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(row, pad, row, pad + insets.bottom),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (items == null)
                if (trashed.hasError)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad / 2),
                    sliver: words('Couldn’t read the trash. ${describeFileError(trashed.error!)}'),
                  )
                else
                  const SliverToBoxAdapter(child: SizedBox.shrink())
              else if (items.isEmpty)
                const EmptySliver(
                  EmptyPage(
                    key: Key('trash-empty'),
                    picture: CatPicture(CatEyes.shut),
                    title: 'Trash is empty',
                  ),
                )
              else ...[
                SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, i) => PageColumn(
                    child: _TrashRow(key: ValueKey(items[i].path), items[i], canWrite: canWrite),
                  ),
                ),
                // In line with the name, as the rows' own padding is not its.
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: pad / 2),
                  sliver: words('Not included in search'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TrashRow extends ConsumerStatefulWidget {
  const _TrashRow(this.item, {super.key, required this.canWrite});

  final TrashedItem item;
  final bool canWrite;

  @override
  ConsumerState<_TrashRow> createState() => _TrashRowState();
}

class _TrashRowState extends ConsumerState<_TrashRow> {
  /// Restore is at work: pressed twice, it runs once.
  bool _busy = false;

  Future<void> _putBack() async {
    final actions = ref.read(noteActionsProvider);
    if (actions == null || _busy) return;
    setState(() => _busy = true);
    final notices = Notices.of(context);
    try {
      notices.say(restoredWords(await actions.restore(widget.item.path)), key: const Key('restored-notice'));
    } on Object catch (e) {
      notices.say(describeFileError(e), icon: AppIcons.warning, key: const Key('trash-error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final parent = item.from?.parent;
    final title = itemTitle(item.from ?? item.path);
    final about = [
      if (parent == null)
        'Folder not known'
      else
        parent.isRoot ? 'From the vault root' : 'From ${parent.value}',
      if (item.isFolder && item.files > 0) countWords((notes: item.notes, files: item.files)),
      if (item.deleted case final at?) relativeTime(at.toLocal(), DateTime.now()),
    ].join(' · ');
    return FItem(
      key: ValueKey('trash-${item.path.name}'),
      prefix: Icon(item.isFolder ? AppIcons.folder : itemIcon(item.kind)),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(about, maxLines: 2, overflow: TextOverflow.ellipsis),
      suffix: widget.canWrite
          ? FButton(
              key: ValueKey('put-back-${item.path.name}'),
              variant: .outline,
              size: .sm,
              mainAxisSize: .min,
              semanticsLabel: 'Restore $title',
              onPress: _busy ? null : _putBack,
              child: const Text('Restore'),
            )
          : null,
    );
  }
}
