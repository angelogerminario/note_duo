import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../features/library/library.dart';
import '../features/search/search.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_keys.dart';
import 'app_screen.dart';
import 'command_list.dart';
import 'page_kind.dart';
import 'shell_state.dart';

/// The quick switcher or the palette, whichever is open.
class _Dialogs {
  Object? _which;
  CommandDialogHold? _hold;
}

final _dialogsProvider = Provider<_Dialogs>((ref) => _Dialogs());

/// Opens a command dialog in place of the one that is open; the same one again only closes.
void _toggle(BuildContext context, WidgetRef ref, Object which, void Function(CommandDialogHold hold) open) {
  final dialogs = ref.read(_dialogsProvider);
  final closed = dialogs._hold?.close() ?? false;
  dialogs._hold = null;
  if (closed && dialogs._which == which) return;
  final hold = CommandDialogHold(
    keys: withCtrlToo({
      AppKeys.quickOpen: () => openQuickSwitcher(context, ref),
      AppKeys.palette: () => openCommandPalette(context, ref),
      // Where a page has nothing to find in it, ⌘F is the quick switcher.
      AppKeys.find: () {
        if (activePageFind(ref) == null) openQuickSwitcher(context, ref);
      },
    }),
  );
  dialogs
    .._which = which
    .._hold = hold;
  open(hold);
}

/// ⌘O: the quick switcher; its Create row makes `<query>.md` headed by the query (a writable vault
/// only).
void openQuickSwitcher(BuildContext context, WidgetRef ref) {
  final session = ref.read(openVaultProvider).value;
  if (session == null) return;
  _toggle(
    context,
    ref,
    showQuickSwitcher,
    (hold) => showQuickSwitcher(
      context,
      ref,
      onCreate: session.readOnly
          ? null
          : (title) => newNote(context, ref, title: title, body: '# $title\n\n'),
      hold: hold,
    ),
  );
}

/// The active page's find, when it has one.
PageFind? activePageFind(WidgetRef ref) {
  final tab = ref.read(workspaceProvider).value?.activeTab;
  if (tab == null || !PageKind.of(tab.destination).finds) return null;
  return ref.read(pageFindProvider(tab.current.id));
}

/// ☰'s shortcut (⌃⌘S) and command: shows or hides the sidebar; a phone's Notes, whose Home is
/// the sidebar's page (internal 1179), goes Home.
void toggleSidebar(BuildContext context, WidgetRef ref) {
  final phone = ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);
  if (phone && ref.read(appScreenProvider) == AppScreen.notes) {
    ref.read(workspaceProvider.notifier).goHome();
  } else {
    ref.read(shellProvider.notifier).toggleSidebar();
  }
}

/// ⌘F and the header's 🔍: find in this page on a note or a canvas, else the quick switcher.
void findInPage(BuildContext context, WidgetRef ref) {
  if (activePageFind(ref) case final find?) return find.show();
  openQuickSwitcher(context, ref);
}

/// A note or file picked in the quick switcher (a canvas's Note card); null when closed.
Future<VaultPath?> pickVaultFile(BuildContext context, WidgetRef ref) async {
  VaultPath? picked;
  await showQuickSwitcher(context, ref, onPick: (path) => picked = path);
  return picked;
}

/// ⌘P: the command palette with the commands that apply now.
void openCommandPalette(BuildContext context, WidgetRef ref) => _toggle(
  context,
  ref,
  showCommandPalette,
  (hold) => showCommandPalette(context, appCommands(context, ref), file: _openFile(ref), hold: hold),
);

/// The open file's name, for the palette's heading; null when none is.
String? _openFile(WidgetRef ref) {
  if (ref.read(appScreenProvider) != AppScreen.notes) return null;
  final path = ref.read(workspaceProvider).value?.current.path;
  return path == null ? null : itemTitle(path);
}
