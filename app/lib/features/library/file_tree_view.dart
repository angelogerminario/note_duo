import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'file_menu.dart';
import 'file_tree.dart';
import 'library_state.dart';
import 'move_drop_target.dart';
import 'pins.dart';
import 'stuck_folders.dart';
import 'trash.dart' show countOf, countWords;
import 'tree_motion.dart';

/// The vault's files as a sliver of forui's [FSidebarItem]s, for the sidebar's list (internal DESIGN
/// §6, internal FORUI L4): each row its icon and name, a folder's with a chevron at its end, a level
/// in per folder (forui's step for an item's children).
///
/// Not forui's nesting items: those lay out every row of every open folder; this lays out
/// only the rows on screen ([SidebarSection]). A folder's row opens and closes it; a file's row
/// opens it in the active tab. Right click (long press on a touch device: hold, then let go)
/// shows the row's menu; in a vault that can be written, a row drags onto a folder to move.
/// Scrolled into an open folder, its row stays at the top until its last file has passed
/// ([StuckFolders]); a tap there closes the folder, back at its place in the tree.
/// [folded]: no rows, gone as a closed folder's go. [grouped] (a phone's Home): in a group of the
/// page, a line between its rows, the folders in the accent with how much they hold.
class FileTreeSliver extends ConsumerWidget {
  const FileTreeSliver({
    super.key,
    this.selected,
    this.folded = false,
    this.grouped = false,
    this.covered = 0,
    this.band,
  });

  /// The active tab's file, highlighted.
  final VaultPath? selected;
  final bool folded, grouped;

  /// How much of the scroll view's bottom something floats over: a row brought into view
  /// ([treeRevealProvider]) comes up clear of it.
  final double covered;

  /// Where the folder scrolled into keeps its row; none: at the sidebar's top, on its color.
  final StuckBand? band;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = ref.watch(fileTreeProvider);
    final expanded = ref.watch(expandedFoldersProvider);
    if (tree == null) return const SliverToBoxAdapter(child: SizedBox.shrink());
    if (tree.isEmpty) {
      if (folded) return const SliverToBoxAdapter(child: SizedBox.shrink());
      return const SliverToBoxAdapter(child: SidebarHint('This vault is empty'));
    }
    final rows = folded ? const <TreeRow>[] : visibleRows(tree, expanded.contains);
    final side = context.theme.sidebarStyle.groupStyle.padding.resolve(Directionality.of(context)).left;
    return AnimatedTreeRows<TreeRow>(
      rows: rows,
      keyOf: (row) => row.node.path,
      extent: SidebarRowSlot.extentOf(context),
      show: ref.watch(treeRevealProvider),
      onShown: ref.read(treeRevealProvider.notifier).done,
      covered: covered,
      band: band ?? StuckBand(color: context.tokens.sidebarBackground),
      side: side,
      levelOf: (row) => row.depth.length,
      stuckBuilder: (context, row, toRow) => _TreeRow(
        row: row,
        expanded: true,
        selected: false,
        grouped: grouped,
        keyPrefix: 'sidebar-stuck-',
        toRow: toRow,
      ),
      // What [_TreeRow] is made from here, and what of the node it shows: a file made elsewhere makes
      // the whole tree anew.
      lookOf: (row) => (
        row.node.item.kind,
        row.depth.length,
        row.node.isFolder ? row.node.inside : null,
        expanded.contains(row.node.path),
        row.node.path == selected,
        grouped,
        row == rows.firstOrNull,
      ),
      itemBuilder: (row) => _TreeRow(
        row: row,
        expanded: expanded.contains(row.node.path),
        selected: row.node.path == selected,
        grouped: grouped,
        ruled: grouped && row.depth.length == 1 && row != rows.firstOrNull,
      ),
    );
  }
}

/// The Pinned section's rows ([pinnedRowsProvider]) as a sliver: rows of the file tree, keyed
/// `sidebar-pin-<path>`, a pin's menu with Unpin and Move Up/Down.
/// [folded]: no rows, gone as a closed folder's go.
class PinnedSliver extends ConsumerWidget {
  const PinnedSliver({super.key, this.selected, this.folded = false, this.grouped = false});

  /// The active tab's file, highlighted.
  final VaultPath? selected;
  final bool folded, grouped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pinned = ref.watch(pinnedRowsProvider);
    final expanded = ref.watch(expandedFoldersProvider);
    if (pinned == null || pinned.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    final rows = folded ? const <PinnedRow>[] : pinned;
    return AnimatedTreeRows<PinnedRow>(
      rows: rows,
      extent: SidebarRowSlot.extentOf(context),
      // A pin's own row by its id; a row inside a pinned folder by the pin and its path.
      keyOf: (r) => r.pin?.id ?? '${r.row.depth.first.$1}:${r.row.node.path}',
      itemBuilder: (r) => _TreeRow(
        row: r.row,
        pin: r.pin,
        keyPrefix: 'sidebar-pin-',
        expanded: expanded.contains(r.row.node.path),
        selected: r.row.node.path == selected,
        grouped: grouped,
        ruled: grouped && r.pin != null && r != rows.firstOrNull,
      ),
    );
  }
}

class _TreeRow extends ConsumerStatefulWidget {
  const _TreeRow({
    required this.row,
    required this.expanded,
    required this.selected,
    this.pin,
    this.keyPrefix = 'sidebar-file-',
    this.toRow,
    this.grouped = false,
    this.ruled = false,
  });

  final TreeRow row;
  final bool expanded;
  final bool selected;

  /// The pin this row shows, in the Pinned section.
  final Bookmark? pin;

  /// Its item's key is this and the path.
  final String keyPrefix;

  /// The folder's row kept at the top of the list: scrolls to its place in the tree.
  final VoidCallback? toRow;

  /// In a group of a page, and with a line over it ([FileTreeSliver.grouped]).
  final bool grouped, ruled;

  @override
  ConsumerState<_TreeRow> createState() => _TreeRowState();
}

class _TreeRowState extends ConsumerState<_TreeRow> {
  FileNode get _node => widget.row.node;
  VaultPath get _path => _node.path;

  /// Where a drop on this row goes: into the folder, or next to the file.
  VaultPath get _dropFolder => _node.isFolder ? _path : (_path.parent ?? VaultPath.root);

  void _open() {
    ref.read(treeRevealProvider.notifier).picked(_path);
    ref.read(workspaceProvider.notifier).open(Destination.open(_path, _node.item.kind));
  }

  @override
  Widget build(BuildContext context) {
    final canWrite = ref.watch(noteActionsProvider.select((a) => a?.canWrite ?? false));
    final dropHere = ref.watch(libraryDropTargetProvider.select((t) => _node.isFolder && t == _path));
    final open = _node.isFolder && widget.expanded;
    final look = _node.isFolder ? ref.watch(folderLooksProvider.select((l) => l.value?[_path])) : null;
    final expanded = ref.read(expandedFoldersProvider.notifier);
    final file = pathIcon(context, _node.item.path);
    // A file's icon is quiet beside its name, whatever its kind: folders stand out. The page you are
    // on has the accent's.
    final quiet = !widget.selected;
    // A folder opens and closes on a tap, its chevron says which; → and ← open and close it
    // from the keyboard.
    final stuck = widget.toRow != null;
    void toggle() {
      widget.toRow?.call();
      expanded.setExpanded(_path, !open);
    }

    Widget row = FSidebarItem(
      key: ValueKey('${widget.keyPrefix}${_path.value}'),
      selected: widget.selected,
      icon: _node.isFolder
          ? Icon(
              folderIcon(look),
              color:
                  folderColor(look, context.tokens.named) ??
                  (widget.grouped ? context.theme.colors.primary : null),
            )
          : Icon(file, color: quiet ? context.theme.colors.mutedForeground : null),
      label: Row(
        children: [
          Expanded(
            child: RowName(
              itemTitle(_path),
              style: stuck ? const TextStyle(fontWeight: FontWeight.w600) : null,
            ),
          ),
          if (widget.grouped && _node.isFolder && _node.inside.files > 0)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.tokens.gap / 2),
              child: Text(
                '${countOf(_node.inside)}',
                // As high as the row's own text: the row stays its height.
                style: context.text.mutedSm.copyWith(height: 1),
              ),
            ),
          if (_node.isFolder) SidebarChevron(open: open),
        ],
      ),
      onPress: _node.isFolder ? toggle : _open,
    );
    if (_node.isFolder) {
      row = CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => expanded.setExpanded(_path, true),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => expanded.setExpanded(_path, false),
        },
        child: row,
      );
    }
    row = MoveDropTarget(
      folder: _dropFolder,
      child: MoveDropTarget.highlight(context, dropHere: dropHere, child: row),
    );
    final pinned = ref.watch(pinsProvider.select((p) => p.value?.isPinned(_path) ?? false));
    final reveal = ref.watch(vaultRevealProvider);
    List<FItemGroupMixin> menu() => fileMenu(
      context,
      ref,
      _node.item,
      canWrite: canWrite,
      pinned: pinned,
      reveal: reveal,
      pin: widget.pin,
      sheet: menusAreSheets(context),
    );
    final subject = MenuSubject(
      icon: IconTheme.merge(
        data: IconThemeData(size: 22 * context.tokens.scaling),
        child: Icon(
          _node.isFolder ? folderIcon(look) : file,
          color: _node.isFolder ? folderColor(look, context.tokens.named) : null,
        ),
      ),
      title: itemTitle(_path),
      about: _about,
    );
    row = canWrite
        ? _draggable(row, menu, subject)
        : AppContextMenu(menuOf: menu, subject: subject, child: row);
    return SidebarRowSlot(
      depth: widget.row.depth.length - 1,
      lines: _lines(context),
      ruled: widget.ruled,
      child: row,
    );
  }

  /// Under its name in a phone's sheet: a folder's count of notes, where a file is.
  String _about() {
    if (!_node.isFolder) {
      final folder = _path.parent;
      return folder == null || folder.isRoot ? 'Vault root' : folder.value;
    }
    return _node.inside.files == 0 ? 'Empty folder' : 'Folder · ${countWords(_node.inside)}';
  }

  /// A line for each open folder it is in: in the folder's colour, if it has one.
  List<SidebarLine> _lines(BuildContext context) {
    final folders = <VaultPath>[];
    for (
      VaultPath? p = _path.parent;
      folders.length < widget.row.depth.length - 1 && p != null;
      p = p.parent
    ) {
      folders.add(p);
    }
    if (folders.isEmpty) return const [];
    final named = context.tokens.named;
    return [
      for (final folder in folders.reversed)
        SidebarLine.of(folderColor(ref.watch(folderLooksProvider.select((l) => l.value?[folder])), named)),
    ];
  }

  /// A mouse drags at once, a touch after a hold; a hold that doesn't move: the menu.
  Widget _draggable(Widget child, List<FItemGroupMixin> Function() menu, MenuSubject subject) =>
      DragWithMenu<LibraryDrag>(
        data: LibraryDrag(_path),
        feedback: _DragFeedback(path: _path, kind: _node.item.kind),
        menuOf: menu,
        subject: subject,
        child: child,
      );
}

/// What follows the pointer while a row is dragged: its icon and name on a card.
class _DragFeedback extends StatelessWidget {
  const _DragFeedback({required this.path, required this.kind});

  final VaultPath path;
  final VaultItemKind kind;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final theme = context.theme;
    return Transform.translate(
      offset: Offset(gap, gap),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colors.background,
          border: Border.all(color: theme.colors.border),
          borderRadius: theme.style.borderRadius.md,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gap * 1.5, vertical: gap),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap,
            children: [
              Icon(itemIcon(kind), size: 16, color: theme.colors.mutedForeground),
              Text(itemTitle(path), style: context.text.sm),
            ],
          ),
        ),
      ),
    );
  }
}
