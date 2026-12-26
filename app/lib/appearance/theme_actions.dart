import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../design/design.dart';
import '../platform/file_dialogs.dart';
import '../platform/theme_files.dart';
import '../services/services.dart';
import 'add_theme.dart';
import 'theme_pick.dart';
import 'theme_transfer.dart';

/// Whether theme [id] is one of the open vault's.
bool isVaultTheme(String id) => id.startsWith('vault:');

/// What can be done to [theme]: a copy of it in the vault (of the look on screen, for the one in use)
/// and a file of it; the vault's own are renamed and deleted too. [context] is the page's.
List<FItemGroupMixin> themeMenu(
  BuildContext context,
  WidgetRef ref,
  ThemeChoice theme, {
  required bool writable,
}) {
  final (:id, :name, about: _, look: _, own: _) = theme;
  final own = writable && isVaultTheme(id);
  MenuAction action(String key, IconData icon, String title, Future<void> Function() run) => MenuAction(
    key: Key('theme-$key-$id'),
    icon: icon,
    title: title,
    destructive: key == 'delete',
    onPress: () => unawaited(run()),
  );
  return [
    FItemGroup(
      children: [
        if (writable)
          action('duplicate', AppIcons.duplicate, 'Duplicate', () => _duplicate(context, ref, theme)),
        if (own) action('rename', AppIcons.rename, 'Rename…', () => _rename(context, ref, id, name)),
        action('export', AppIcons.share, 'Export…', () => _export(context, ref, theme)),
      ],
    ),
    if (own)
      FItemGroup(
        children: [action('delete', AppIcons.delete, 'Delete…', () => _delete(context, ref, id, name))],
      ),
  ];
}

/// [theme] as a file of its own keeps it: a vault's as it was written, a built-in one whole; the one
/// in use as it is on screen, with the user's changes.
ThemeDoc _whole(WidgetRef ref, ThemeChoice theme) {
  final options = ref.read(appearanceProvider);
  final doc = options.theme == theme.id && options.changed
      ? themeToKeep(ref.read(themeDocProvider))
      : isVaultTheme(theme.id)
      ? theme.own
      : themeToKeep(theme.look);
  return doc.copyWith(name: theme.name);
}

Future<void> _duplicate(BuildContext context, WidgetRef ref, ThemeChoice theme) async {
  final inUse = ref.read(appearanceProvider).theme == theme.id;
  final names = {for (final c in ref.read(themeChoicesProvider)) c.name};
  var name = '${theme.name} Copy';
  for (var n = 2; names.contains(name); n++) {
    name = '${theme.name} Copy $n';
  }
  final id = await ref.read(vaultThemesProvider.notifier).add(_whole(ref, theme).copyWith(name: name));
  if (id == null || !context.mounted) return;
  if (inUse) return pickTheme(context, ref, 'vault:$id', name: name);
  tellTheme(context, 'Added “$name” to this vault');
}

Future<void> _rename(BuildContext context, WidgetRef ref, String id, String name) async {
  final typed = (await askName(context, title: 'Rename Theme', initial: name))?.trim() ?? '';
  if (typed.isEmpty || !context.mounted) return;
  await ref.read(vaultThemesProvider.notifier).rename(id.substring('vault:'.length), typed);
}

Future<void> _export(BuildContext context, WidgetRef ref, ThemeChoice theme) async {
  final doc = _whole(ref, theme);
  final files = ref.read(themeFilesProvider);
  final bool saved;
  try {
    saved = await exportTheme(files, doc);
  } on FileDialogUnavailable catch (e) {
    if (context.mounted) tellTheme(context, e.message);
    return;
  }
  if (saved && context.mounted) tellTheme(context, 'Exported “${themeFileName(doc)}”');
}

Future<void> _delete(BuildContext context, WidgetRef ref, String id, String name) async {
  final yes = await askConfirm(
    context,
    id: 'theme-delete',
    title: 'Delete “$name”?',
    message: 'Deletes this theme on all your devices.',
    action: 'Delete Theme',
    destructive: true,
  );
  if (!yes || !context.mounted) return;
  final appearance = ref.read(appearanceProvider.notifier);
  await ref.read(vaultThemesProvider.notifier).remove(id.substring('vault:'.length));
  appearance.change((o) => o.without(id));
  if (context.mounted) tellTheme(context, 'Deleted “$name”');
}
