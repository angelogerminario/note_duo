import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../appearance/appearance.dart';
import '../design/design.dart';
import '../editor/editor.dart' show ToolbarShown, toggleToolbar;
import '../features/library/library.dart';
import '../features/search/search.dart';
import '../features/settings/settings.dart' show SettingsPage;
import '../features/terminal/terminal.dart';
import '../git_ui/version_history.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_commands.dart';
import 'app_keys.dart';
import 'app_menus.dart';
import 'app_screen.dart';
import 'page_kind.dart';
import 'shell_inspector.dart' show InspectorTab, inspectorTabProvider;
import 'shell_state.dart';

/// Runs command [id] if it is among those that apply now, as its key and its place in the Mac's
/// menus do.
void runCommand(BuildContext context, WidgetRef ref, String id) =>
    appCommands(context, ref).where((c) => c.id == id).firstOrNull?.run();

/// Every command that applies now, the one list of them: the palette shows it, the keys
/// ([AppKeys.commands]) and the Mac's menus run it by id ([runCommand]). In the palette's order: what
/// can be made (a writable vault's), where to go, the tabs, the rest of the app's, the open file's.
List<AppCommand> appCommands(BuildContext context, WidgetRef ref) {
  final session = ref.read(openVaultProvider).value, workspace = ref.read(workspaceProvider).value;
  if (session == null || workspace == null) return const [];
  final now = _Now(context, ref, session, workspace);
  return [
    if (now.canWrite) ..._making(now),
    ..._finding(now),
    ..._tabs(now),
    ..._app(now),
    if (now.file case final file?) ..._file(now, file),
  ];
}

/// The app as it stands: what a command asks to know whether it applies.
class _Now {
  _Now(this.context, this.ref, VaultSession session, this.workspace)
    : canWrite = !session.readOnly,
      screen = ref.read(appScreenProvider);

  final BuildContext context;
  final WidgetRef ref;
  final Workspace workspace;
  final bool canWrite;
  final AppScreen screen;

  /// The tabs' and the open file's commands are Notes' (the other screens have no tabs).
  bool get notes => screen == AppScreen.notes;
  VaultPath? get file => notes ? workspace.current.path : null;
  WorkspaceNotifier get tabs => ref.read(workspaceProvider.notifier);
}

AppCommand _command(
  String id,
  String title,
  IconData icon,
  VoidCallback run, {
  CommandSection section = CommandSection.more,
  String? short,
  bool destructive = false,
}) => AppCommand(
  id: id,
  title: title,
  short: short,
  icon: icon,
  run: run,
  shortcut: AppKeys.commands[id],
  section: section,
  destructive: destructive,
);

List<AppCommand> _making(_Now now) {
  final _Now(:context, :ref) = now;
  AppCommand make(String id, String title, String short, IconData icon, VoidCallback run) =>
      _command(id, title, icon, run, section: CommandSection.make, short: short);
  return [
    make('app.newNote', 'New Note', 'Note', AppIcons.note, () => newNote(context, ref)),
    make(
      'app.newCanvas',
      'New Canvas',
      'Canvas',
      AppIcons.canvas,
      () => newCanvas(context, ref),
    ),
    make(
      'app.newPaper',
      'New Paper',
      'Paper',
      AppIcons.paper,
      () => newCanvas(context, ref, paper: true),
    ),
    for (final k in NoteKind.values)
      make('app.new.${k.id}', 'New ${k.label}', k.label, k.icon, () => newOfKind(context, ref, k)),
    make(
      'app.newFolder',
      'New Folder',
      'Folder',
      AppIcons.folder,
      () => newFolder(context, ref, VaultPath.root),
    ),
  ];
}

List<AppCommand> _finding(_Now now) {
  final _Now(:context, :ref) = now;
  return [
    _command(
      'app.quickOpen',
      'Search',
      AppIcons.search,
      () => openQuickSwitcher(context, ref),
      section: CommandSection.go,
    ),
    if (now.notes && PageKind.of(now.workspace.activeTab.destination).finds)
      _command(
        'app.find',
        'Find in Page',
        FLucideIcons.textSearch,
        () => findInPage(context, ref),
        section: CommandSection.file,
      ),
    _command(
      'app.home',
      'Go Home',
      AppIcons.home,
      now.tabs.goHome,
      section: CommandSection.go,
      short: 'Home',
    ),
  ];
}

List<AppCommand> _tabs(_Now now) {
  final _Now(:tabs, :workspace, :notes) = now;
  final tab = workspace.activeTab;
  return [
    _command('app.newTab', 'New Tab', FLucideIcons.squarePlus, tabs.openInNewTab),
    if (notes) _command('app.closeTab', 'Close Tab', FLucideIcons.squareX, tabs.closeActiveTab),
    if (workspace.canReopenClosedTab)
      _command('app.reopenTab', 'Reopen Closed Tab', AppIcons.undo, tabs.reopenClosedTab),
    if (notes && workspace.tabs.length > 1) ...[
      _command('app.nextTab', 'Next Tab', FLucideIcons.arrowRightToLine, () => tabs.activateAdjacentTab(1)),
      _command(
        'app.previousTab',
        'Previous Tab',
        FLucideIcons.arrowLeftToLine,
        () => tabs.activateAdjacentTab(-1),
      ),
    ],
    if (notes && tab.canGoBack) _command('app.back', 'Go Back', FLucideIcons.arrowLeft, tabs.goBack),
    if (notes && tab.canGoForward)
      _command('app.forward', 'Go Forward', FLucideIcons.arrowRight, tabs.goForward),
  ];
}

List<AppCommand> _app(_Now now) {
  final _Now(:context, :ref) = now;
  void go(AppScreen screen) => ref.read(appScreenProvider.notifier).go(screen);
  return [
    _command(
      'app.sidebar',
      'Toggle Sidebar',
      AppIcons.sidebar,
      () => toggleSidebar(context, ref),
      section: CommandSection.go,
      short: 'Sidebar',
    ),
    if (ToolbarShown.counts(context))
      _command('app.toolbar', 'Toggle Toolbar', FLucideIcons.type, () => toggleToolbar(ref)),
    for (final s in AppScreen.values)
      if (s != now.screen)
        _command(
          s.command,
          'Go to ${s.label}',
          s.icon,
          () => go(s),
          section: CommandSection.go,
          short: s.label,
        ),
    _command(
      'app.vaults',
      'Switch Vault…',
      AppIcons.vault,
      () => openVaultsPanel(context),
      section: CommandSection.go,
      short: 'Another Vault…',
    ),
    _command(
      'app.settings',
      'Settings…',
      AppIcons.settings,
      () => openAppSettings(context),
      section: CommandSection.go,
    ),
    _command('app.theme', 'Theme…', FLucideIcons.swatchBook, () {
      showThemeList(context, ref, onAdjust: () => openAppSettings(context, SettingsPage.appearance)).ignore();
    }),
    _command(
      'app.appearance',
      'Appearance',
      AppIcons.color,
      () => openAppSettings(context, SettingsPage.appearance),
    ),
    // On computers: the right panel's Terminal tab, the vault's shell (internal 1222).
    if (ref.read(vaultTerminalProvider) != null)
      _command(
        'vault.terminal',
        'Show Terminal',
        FLucideIcons.squareTerminal,
        () {
          go(AppScreen.notes);
          ref.read(inspectorTabProvider.notifier).choose(InspectorTab.terminal);
          ref.read(shellProvider.notifier).setInspectorShown(true);
        },
        section: CommandSection.go,
        short: 'Terminal',
      ),
  ];
}

/// The open [file]'s: under its name in the palette the ones used most, the others under More.
List<AppCommand> _file(_Now now, VaultPath file) {
  final _Now(:context, :ref) = now;
  final name = '“${itemTitle(file)}”', reveal = ref.read(vaultRevealProvider);
  AppCommand here(
    String id,
    String title,
    String short,
    IconData icon,
    VoidCallback run, {
    bool destructive = false,
  }) => _command(id, title, icon, run, section: CommandSection.file, short: short, destructive: destructive);
  void copy(String text) => unawaited(Clipboard.setData(ClipboardData(text: text)));
  return [
    _command(
      'file.newTab',
      'Open $name in New Tab',
      FLucideIcons.squarePlus,
      () => now.tabs.open(now.workspace.current, newTab: true),
      short: 'Open in New Tab',
    ),
    if (ref.read(vaultSyncProvider) != null)
      here(
        'file.history',
        'Version History of $name',
        'Version History',
        AppIcons.history,
        () => openVersionHistory(context, file.value),
      ),
    if (reveal != null)
      _command(
        'file.reveal',
        'Show $name in ${reveal.place}',
        FLucideIcons.folderSearch,
        () => unawaited(reveal.show(file, folder: false)),
      ),
    // Copy Path, from the vault's folder; on a computer Copy Full Path (internal 1161).
    _command(
      'file.copyPath',
      'Copy Path of $name',
      FLucideIcons.clipboardCopy,
      () => copy(file.value),
      short: 'Copy Path',
    ),
    if (reveal != null && AppScrollBehavior.isDesktop)
      _command(
        'file.copyFullPath',
        'Copy Full Path of $name',
        FLucideIcons.hardDrive,
        () => copy(reveal.fullPath(file)),
        short: 'Copy Full Path',
      ),
    if (now.canWrite) ...[
      if (ref.read(pinsProvider).value?.isPinned(file) ?? false)
        _command(
          'file.pin',
          'Unpin $name',
          AppIcons.unpin,
          () => ref.read(pinsProvider.notifier).toggle(file),
          section: CommandSection.file,
        )
      else
        _command(
          'file.pin',
          'Pin $name',
          AppIcons.pin,
          () => ref.read(pinsProvider.notifier).toggle(file),
          section: CommandSection.file,
        ),
      here(
        'file.rename',
        'Rename $name…',
        'Rename…',
        AppIcons.rename,
        () => showRenameDialog(context, ref, file),
      ),
      here(
        'file.move',
        'Move $name To…',
        'Move To…',
        AppIcons.moveTo,
        () => showMoveTo(context, ref, file),
      ),
      here(
        'file.duplicate',
        'Duplicate $name',
        'Duplicate',
        AppIcons.copy,
        () => runFileAction(context, ref, (a) => a.duplicate(file)),
      ),
      here(
        'file.trash',
        'Move $name to Trash',
        'Move to Trash',
        AppIcons.delete,
        () => moveToTrash(context, ref, file),
        destructive: true,
      ),
    ],
  ];
}
