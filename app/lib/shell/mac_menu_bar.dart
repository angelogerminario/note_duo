import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ipados_menu_bar/ipados_menu_bar.dart'
    show IPadAppMenu, IPadEditMenu, IPadFileMenu, IPadOSPlatformMenuDelegate, IPadViewMenu;

import '../editor/editor.dart';
import '../platform/system_words.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_commands.dart';
import 'app_keys.dart';
import 'app_menus.dart';
import 'app_screen.dart';
import 'command_list.dart';
import 'format_menu.dart';

/// Gives the iPad's menu bar (iPadOS 26) the app's menus, as the Mac's has them. Not a phone's: it has
/// no menu bar, and UIKit asks for the menus there all the same, at the first key typed.
void installTabletMenus() {
  if (defaultTargetPlatform != TargetPlatform.iOS || !SystemWords.here.tablet) return;
  WidgetsBinding.instance.platformMenuDelegate = IPadOSPlatformMenuDelegate.create();
}

/// The Mac's menu bar (internal 51): Flutter's [PlatformMenuBar] replaces all of it, so the
/// app, Edit and Window menus are rebuilt here around the screen's own ([file], [view]). Only
/// on the Mac (its channel is the Mac's only); elsewhere [child] alone. One at a time: each
/// screen that has one (the vault gate, the workspace) replaces the other.
class MacMenuBar extends StatelessWidget {
  const MacMenuBar({
    super.key,
    required this.onSettings,
    this.file = const [],
    this.format = const [],
    this.view = const [],
    this.go = const [],
    required this.child,
  });

  final VoidCallback onSettings;
  final List<PlatformMenuItem> file;
  final List<PlatformMenuItem> format;
  final List<PlatformMenuItem> view;
  final List<PlatformMenuItem> go;
  final Widget child;

  /// The Mac, and the iPad once [installTabletMenus] ran.
  static bool get _shown =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          WidgetsBinding.instance.platformMenuDelegate is IPadOSPlatformMenuDelegate);

  @override
  Widget build(BuildContext context) {
    if (!_shown) return child;
    final menus = defaultTargetPlatform == TargetPlatform.iOS ? iPadMenus : macMenus;
    return PlatformMenuBar(
      menus: MenusCovered._of(context)
          ? menus(onSettings: null)
          : menus(onSettings: onSettings, file: file, format: format, view: view, go: go),
      child: child,
    );
  }
}

/// While the vault is [covered] by its lock, the menu bar under it has none of the screen's menus: they
/// would still work. Handed down, as what is under the cover watches no provider (internal 1934).
class MenusCovered extends InheritedWidget {
  const MenusCovered({super.key, required this.covered, required super.child});

  final bool covered;

  static bool _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MenusCovered>()?.covered ?? false;

  @override
  bool updateShouldNotify(MenusCovered old) => old.covered != covered;
}

/// The menus of [MacMenuBar], in the Mac's order: the app's, File, Edit, Format, View, Go, Window.
List<PlatformMenuItem> macMenus({
  required VoidCallback? onSettings,
  List<PlatformMenuItem> file = const [],
  List<PlatformMenuItem> format = const [],
  List<PlatformMenuItem> view = const [],
  List<PlatformMenuItem> go = const [],
}) {
  PlatformMenuItemGroup provided(List<PlatformProvidedMenuItemType> types) =>
      PlatformMenuItemGroup(members: [for (final type in types) PlatformProvidedMenuItem(type: type)]);
  return [
    PlatformMenu(
      label: 'Note Duo',
      menus: [
        provided(const [PlatformProvidedMenuItemType.about]),
        PlatformMenuItemGroup(
          members: [PlatformMenuItem(label: 'Settings…', shortcut: AppKeys.settings, onSelected: onSettings)],
        ),
        provided(const [PlatformProvidedMenuItemType.servicesSubmenu]),
        provided(const [
          PlatformProvidedMenuItemType.hide,
          PlatformProvidedMenuItemType.hideOtherApplications,
          PlatformProvidedMenuItemType.showAllApplications,
        ]),
        provided(const [PlatformProvidedMenuItemType.quit]),
      ],
    ),
    if (file.isNotEmpty) PlatformMenu(label: 'File', menus: file),
    const PlatformMenu(label: 'Edit', menus: _edit),
    if (format.isNotEmpty) PlatformMenu(label: 'Format', menus: format),
    if (view.isNotEmpty) PlatformMenu(label: 'View', menus: view),
    if (go.isNotEmpty) PlatformMenu(label: 'Go', menus: go),
    PlatformMenu(
      label: 'Window',
      menus: [
        provided(const [
          PlatformProvidedMenuItemType.minimizeWindow,
          PlatformProvidedMenuItemType.zoomWindow,
          PlatformProvidedMenuItemType.toggleFullScreen,
        ]),
        provided(const [PlatformProvidedMenuItemType.arrangeWindowsInFront]),
      ],
    ),
  ];
}

/// The iPad's menu bar (iPadOS 26, `ipados_menu_bar`, internal 195): the system's app, File,
/// Edit and View menus with ours in them, then Format and Go; Window stays the system's. UIKit takes a
/// menu's keys before the app, so Edit sends the same text intents as the Mac's, which the
/// editor and text fields handle. A shortcut on a key the package can't name (Tab, Return) is left
/// out of the menu, and so is one another item has already: UIKit ends the app when a menu has the
/// same keys twice, on an iPhone too, at the first key typed. The keys themselves still work.
List<PlatformMenuItem> iPadMenus({
  required VoidCallback? onSettings,
  List<PlatformMenuItem> file = const [],
  List<PlatformMenuItem> format = const [],
  List<PlatformMenuItem> view = const [],
  List<PlatformMenuItem> go = const [],
}) {
  final taken = {
    for (final group in _edit)
      for (final item in group.members)
        if (item.shortcut case final SingleActivator keys) _keysName(keys),
  };
  List<PlatformMenuItem> safe(List<PlatformMenuItem> items) => _safeKeysOnly(items, taken);
  return [
    IPadAppMenu(
      additionalItems: safe([
        PlatformMenuItem(label: 'Settings…', shortcut: AppKeys.settings, onSelected: onSettings),
      ]),
    ),
    IPadFileMenu(additionalItems: safe(file)),
    IPadEditMenu(
      onUndoIntent: _undo,
      onRedoIntent: _redo,
      onCutIntent: _cut,
      onCopyIntent: CopySelectionTextIntent.copy,
      onPasteIntent: _paste,
      onSelectAllIntent: _selectAll,
    ),
    IPadViewMenu(additionalItems: safe(view)),
    if (format.isNotEmpty) PlatformMenu(label: 'Format', menus: safe(format)),
    if (go.isNotEmpty) PlatformMenu(label: 'Go', menus: safe(go)),
  ];
}

/// [items] with only the shortcuts that can be in the menu bar: on a key with a one-letter name, and
/// not in [taken], the ones of the items before.
List<PlatformMenuItem> _safeKeysOnly(List<PlatformMenuItem> items, Set<String> taken) => [
  for (final item in items)
    if (item is PlatformMenuItemGroup)
      PlatformMenuItemGroup(members: _safeKeysOnly(item.members, taken))
    else if (item is PlatformMenu)
      PlatformMenu(label: item.label, menus: _safeKeysOnly(item.menus, taken))
    else if (item.shortcut case final SingleActivator keys
        when keys.trigger.keyLabel.length != 1 || !_take(keys, taken))
      PlatformMenuItem(
        label: item.label,
        onSelected: item.onSelected,
        onSelectedIntent: item.onSelectedIntent,
      )
    else
      item,
];

/// Whether [keys] were free; they are [taken] from now on (`SingleActivator` has no equality).
bool _take(SingleActivator keys, Set<String> taken) => taken.add(_keysName(keys));

String _keysName(SingleActivator keys) =>
    '${keys.trigger.keyId} ${keys.control} ${keys.shift} ${keys.alt} ${keys.meta}';

const _undo = UndoTextIntent(SelectionChangedCause.keyboard);
const _redo = RedoTextIntent(SelectionChangedCause.keyboard);
const _cut = CopySelectionTextIntent.cut(SelectionChangedCause.keyboard);
const _paste = PasteTextIntent(SelectionChangedCause.keyboard);
const _selectAll = SelectAllTextIntent(SelectionChangedCause.keyboard);

/// Edit: the text intents, sent to the focused field (Flutter has no provided Edit items). A
/// key the focused field handles itself never reaches the menu, so nothing runs twice.
const _edit = [
  PlatformMenuItemGroup(
    members: [
      PlatformMenuItem(
        label: 'Undo',
        shortcut: SingleActivator(LogicalKeyboardKey.keyZ, meta: true),
        onSelectedIntent: _undo,
      ),
      PlatformMenuItem(
        label: 'Redo',
        shortcut: SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true),
        onSelectedIntent: _redo,
      ),
    ],
  ),
  PlatformMenuItemGroup(
    members: [
      PlatformMenuItem(
        label: 'Cut',
        shortcut: SingleActivator(LogicalKeyboardKey.keyX, meta: true),
        onSelectedIntent: _cut,
      ),
      PlatformMenuItem(
        label: 'Copy',
        shortcut: SingleActivator(LogicalKeyboardKey.keyC, meta: true),
        onSelectedIntent: CopySelectionTextIntent.copy,
      ),
      PlatformMenuItem(
        label: 'Paste',
        shortcut: SingleActivator(LogicalKeyboardKey.keyV, meta: true),
        onSelectedIntent: _paste,
      ),
      PlatformMenuItem(
        label: 'Select All',
        shortcut: SingleActivator(LogicalKeyboardKey.keyA, meta: true),
        onSelectedIntent: _selectAll,
      ),
    ],
  ),
];

/// The workspace's [MacMenuBar]: File (new note, tabs, Quick Open), View (the screens, the
/// sidebar, the palette), Format (the editor's: [formatMenu]) and Go (history, home, tabs), with the keys `WorkspaceShortcuts`
/// binds.
class WorkspaceMenuBar extends ConsumerWidget {
  const WorkspaceMenuBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canWrite = ref.watch(noteActionsProvider.select((a) => a?.canWrite ?? false));
    PlatformMenuItem item(String label, String id, {bool on = true}) => PlatformMenuItem(
      label: label,
      shortcut: AppKeys.commands[id],
      onSelected: on ? () => runCommand(context, ref, id) : null,
    );
    Widget bar(List<PlatformMenuItem> format) => MacMenuBar(
      format: format,
      onSettings: () => openAppSettings(context),
      file: [
        PlatformMenuItemGroup(
          members: [
            item('New Note', 'app.newNote', on: canWrite),
            item('New Tab', 'app.newTab'),
            item('Search…', 'app.quickOpen'),
          ],
        ),
        PlatformMenuItemGroup(
          members: [item('Close Tab', 'app.closeTab'), item('Reopen Closed Tab', 'app.reopenTab')],
        ),
      ],
      view: [
        PlatformMenuItemGroup(
          members: [for (final screen in AppScreen.values) item(screen.label, screen.command)],
        ),
        PlatformMenuItemGroup(
          members: [
            item('Toggle Sidebar', 'app.sidebar'),
            item('Toggle Toolbar', 'app.toolbar'),
            PlatformMenuItem(
              label: 'Command Palette…',
              shortcut: AppKeys.palette,
              onSelected: () => openCommandPalette(context, ref),
            ),
          ],
        ),
      ],
      go: [
        PlatformMenuItemGroup(
          members: [item('Back', 'app.back'), item('Forward', 'app.forward'), item('Home', 'app.home')],
        ),
        PlatformMenuItemGroup(
          members: [item('Next Tab', 'app.nextTab'), item('Previous Tab', 'app.previousTab')],
        ),
        PlatformMenuItemGroup(
          members: [
            for (var n = 1; n <= 9; n++)
              PlatformMenuItem(
                label: n == 9 ? 'Last Tab' : 'Tab $n',
                shortcut: AppKeys.tab(n),
                onSelected: () => ref.read(workspaceProvider.notifier).activateTab(n),
              ),
          ],
        ),
      ],
      child: child,
    );
    return EditorScope(
      child: LastEditorBuilder(
        pick: formatsNow,
        builder: (context, editor, now) => bar(formatMenu(editor, now)),
      ),
    );
  }
}
