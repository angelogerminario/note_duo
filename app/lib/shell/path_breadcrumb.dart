import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'name_field.dart';
import 'page_kind.dart';

/// "Vault › Folder › Subfolder" in the page header: a note's name is large in its page (a tag's and
/// the Trash's too), so the path leaves it out; a canvas's, a PDF's and another page's, said nowhere else in
/// the page, ends it, a file's renamed in place. The vault and each folder are a menu of what they
/// hold (like Finder's path bar): subfolders as submenus of their files, then files; picking one opens
/// it in this tab. The outer folders that don't fit wait behind a …, which lists them, each set in
/// under the one that holds it, with the same menus; the path's end is cut short last.
class PathBreadcrumb extends StatelessWidget {
  const PathBreadcrumb({super.key, required this.session, required this.destination, this.muted});

  final VaultSession session;
  final Destination destination;

  /// The folders' colour (`ShellTokens.barMuted`); the theme's muted one without.
  final Color? muted;

  /// Folders from the top of the vault down to the page's own folder.
  static List<VaultPath> foldersOf(VaultPath? path) {
    final parts = path?.components ?? const <String>[];
    return [for (var i = 1; i < parts.length; i++) VaultPath(parts.sublist(0, i).join('/'))];
  }

  @override
  Widget build(BuildContext context) {
    final path = destination.path;
    final file = path != null && path.kind != VaultItemKind.folder ? path : null;
    final all = [
      (path: VaultPath.root, name: session.record.name),
      for (final folder in foldersOf(path)) (path: folder, name: folder.name),
    ];
    // The path's end: the page's name, or a note's own folder.
    final named = !PageKind.of(destination).namesItself;
    final folders = named ? all : all.sublist(0, all.length - 1);
    final muted = this.muted;
    final look = muted == null
        ? const FBreadcrumbStyleDelta.context()
        : FBreadcrumbStyleDelta.delta(
            textStyle: .delta([.base(.delta(color: muted))]),
            iconStyle: .delta(color: muted),
          );
    final style = look(context.theme.breadcrumbStyle);
    return LayoutBuilder(
      key: const Key('breadcrumb'),
      builder: (context, constraints) {
        // What each crumb takes, as forui's breadcrumb lays it out: its words in its padding, a
        // chevron after it. A point more, for the words' rounding.
        final chevron = style.iconStyle.size ?? 24;
        double crumb(String words, {bool current = false}) =>
            _wide(
              context,
              words,
              style.textStyle.resolve({if (current) FTappableVariant.selected, context.platformVariant}),
            ) +
            style.padding.horizontal +
            1;
        final room = constraints.maxWidth;
        final widths = [for (final f in folders) crumb(f.name) + chevron];
        final more = _more + style.padding.horizontal + chevron;
        final name = named ? crumb(file?.stem ?? destination.title, current: true) : crumb(all.last.name);
        final hidden = foldedCrumbs(widths, room: room - name, more: more);
        // The name's words have what the crumbs shown leave.
        final left = room - (hidden > 0 ? more : 0) - widths.skip(hidden).fold(0.0, (a, b) => a + b);
        // A side being squeezed shut has less room than the …: cut, not an overflow.
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: FBreadcrumb(
            style: look,
            children: [
              if (hidden > 0) _MoreCrumb(vault: session.vault, folders: folders.sublist(0, hidden)),
              for (final f in folders.skip(hidden)) _folder(f),
              if (named)
                FBreadcrumbItem(
                  current: true,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: math.max(0, left - style.padding.horizontal)),
                    // A file's name is renamed in place (internal 1167).
                    child: file != null
                        ? NameField(key: const Key('crumb-page'), path: file, maxLines: 1)
                        : Text(
                            destination.title,
                            key: const Key('crumb-page'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                )
              else
                _folder(all.last, room: math.max(0, left - style.padding.horizontal)),
            ],
          ),
        );
      },
    );
  }

  _FolderCrumb _folder(({VaultPath path, String name}) folder, {double room = double.infinity}) =>
      _FolderCrumb(
        key: folder.path == VaultPath.root
            ? const Key('crumb-vault')
            : ValueKey('crumb-${folder.path.value}'),
        vault: session.vault,
        folder: folder.path,
        label: folder.name,
        room: room,
      );

  static double _wide(BuildContext context, String words, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: words, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

/// The …'s width.
const _more = 28.0;

/// How many of the outer crumbs ([widths], outermost first) wait behind a … ([more] wide) for the
/// rest to fit in [room]: as few as do.
@visibleForTesting
int foldedCrumbs(List<double> widths, {required double room, required double more}) {
  var all = widths.fold(0.0, (a, b) => a + b);
  if (all <= room) return 0;
  for (final (i, width) in widths.indexed) {
    all -= width;
    if (all + more <= room) return i + 1;
  }
  return widths.length;
}

Future<List<VaultItem>> _list(Vault vault, VaultPath folder) async {
  try {
    return await vault.items(folder);
  } on VaultException {
    return const [];
  }
}

/// A menu of what [folder] holds: its subfolders, each a submenu of its files, then its files.
Future<List<FItemGroupMixin>> _contents(
  BuildContext context,
  WidgetRef ref,
  Vault vault,
  VaultPath folder,
) async {
  final items = await _list(vault, folder);
  final subfolders = [
    for (final item in items)
      if (item.isFolder) item,
  ];
  final inside = {for (final sub in subfolders) sub.path: await _list(vault, sub.path)};
  if (!context.mounted) return const [];
  void open(VaultItem item) =>
      ref.read(workspaceProvider.notifier).open(Destination.open(item.path, item.kind));
  MenuAction file(VaultItem item) =>
      MenuAction(icon: pathIcon(context, item.path), title: itemTitle(item.path), onPress: () => open(item));
  final files = [
    for (final item in items)
      if (!item.isFolder) file(item),
  ];
  return [
    if (subfolders.isNotEmpty)
      FItemGroup(
        children: [
          for (final sub in subfolders)
            MenuSubmenu(
              icon: itemIcon(VaultItemKind.folder),
              title: sub.path.name,
              submenu: [
                FItemGroup(
                  children: [
                    for (final item in inside[sub.path]!)
                      if (!item.isFolder) file(item),
                    if (!inside[sub.path]!.any((i) => !i.isFolder)) const MenuAction(title: 'No Files'),
                  ],
                ),
              ],
            ),
        ],
      ),
    if (files.isNotEmpty) FItemGroup(children: files),
    if (items.isEmpty) FItemGroup(children: const [MenuAction(title: 'Empty Folder')]),
  ];
}

void _show(BuildContext context, List<FItemGroupMixin> menu) =>
    unawaited(showMenuOverlay(context: context, key: const Key('folder-menu'), menu: menu));

class _FolderCrumb extends ConsumerWidget {
  const _FolderCrumb({
    super.key,
    required this.vault,
    required this.folder,
    required this.label,
    required this.room,
  });

  final Vault vault;
  final VaultPath folder;
  final String label;

  /// The most its words take.
  final double room;

  Future<void> _openMenu(BuildContext context, WidgetRef ref) async {
    final menu = await _contents(context, ref, vault, folder);
    if (context.mounted) _show(context, menu);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FBreadcrumbItem(
    onPress: () => unawaited(_openMenu(context, ref)),
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: room),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

/// The … in place of the outer [folders] that don't fit: a menu of them, the vault first, each a
/// step further in, opening what it holds.
class _MoreCrumb extends ConsumerWidget implements FBreadcrumbItem {
  const _MoreCrumb({required this.vault, required this.folders});

  final Vault vault;
  final List<({VaultPath path, String name})> folders;

  Future<void> _openMenu(BuildContext context, WidgetRef ref) async {
    final rows = [
      for (final f in folders)
        if (context.mounted) (folder: f, menu: await _contents(context, ref, vault, f.path)),
    ];
    if (!context.mounted) return;
    final step = context.tokens.gap * 1.25;
    _show(context, [
      FItemGroup(
        children: [
          for (final (i, row) in rows.indexed)
            MenuSubmenu(
              key: ValueKey('path-menu-${row.folder.path.value}'),
              // A long way down, the names keep their room.
              leading: Padding(
                padding: EdgeInsetsDirectional.only(start: step * math.min(i, 5)),
                child: Icon(i == 0 ? AppIcons.home : itemIcon(VaultItemKind.folder)),
              ),
              title: row.folder.name,
              submenu: row.menu,
            ),
        ],
      ),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FBreadcrumbItem(
    key: const Key('crumb-more'),
    onPress: () => unawaited(_openMenu(context, ref)),
    child: SizedBox(
      width: _more,
      child: Icon(AppIcons.more, semanticLabel: 'Folders', size: 18 * context.tokens.scaling),
    ),
  );
}
