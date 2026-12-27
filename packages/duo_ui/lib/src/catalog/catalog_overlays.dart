import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../app_dialog.dart';
import '../chrome_button.dart';
import '../color_dialog.dart';
import '../command_dialog.dart';
import '../drag_menu.dart';
import '../floating_window.dart';
import '../grabber.dart';
import '../matched_text.dart';
import '../menu_rows.dart';
import '../menu_sheet.dart';
import '../menus.dart';
import '../name_dialog.dart';
import '../notices.dart';
import '../panel_header.dart';
import '../panel_title.dart';
import '../pull_sheet.dart';
import '../sheets.dart';
import '../text_styles.dart';
import '../tokens.dart';
import 'catalog_part.dart';

String _about() => 'Projects · 3 pages';

const _subject = MenuSubject(icon: Icon(FLucideIcons.fileText), title: 'Roadmap', about: _about);

const _notes = ['Roadmap', 'Ideas', 'Meeting notes', 'Weekly review', 'Reading list'];

/// What opens over the page: menus, dialogs, panels, tooltips, toasts.
final catalogOverlays = <CatalogPart>[
  CatalogPart(
    id: 'menus',
    title: 'Menus',
    about: 'Long-press (or right-click) the card and the row; the row drags too.',
    shows: const {AppContextMenu, DragWithMenu, FPopover, FTooltip},
    opens: const {MenuAction, MenuSubmenu, MenuButtons, MenuButton, MenuChoices},
    builder: (context) => CatalogColumn([
      CatalogStates([
        Builder(
          builder: (context) => _opener(
            'Menu',
            FLucideIcons.chevronDown,
            () => unawaited(showMenuOverlay(context: context, key: const Key('gallery-menu'), menu: _menu())),
            key: const Key('open-menu'),
          ),
        ),
        Builder(
          builder: (context) => _opener(
            'Menu as a sheet',
            FLucideIcons.panelBottomOpen,
            () => unawaited(showMenuSheet(context, _subject, _menu())),
            key: const Key('open-menu-sheet'),
          ),
        ),
        FPopover(
          popoverBuilder: (context, _) => Padding(
            padding: EdgeInsets.all(context.tokens.gap),
            child: const Text('Anything, beside its button'),
          ),
          builder: (context, controller, _) =>
              _opener('Popover', FLucideIcons.messageSquareText, () => unawaited(controller.toggle())),
        ),
        FTooltip(
          longPress: false,
          tipBuilder: (_, _) => const Text('Its tip'),
          child: _opener('Tooltip', FLucideIcons.info, catalogPress),
        ),
      ]),
      AppContextMenu(
        menu: _menu(),
        child: FCard(
          child: Padding(
            padding: EdgeInsets.all(context.tokens.gap * 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: context.tokens.gap / 2,
              children: [
                Text('A card', style: context.text.sm.semiBold),
                Text('Long-press or right-click for a context menu.', style: context.text.mutedSm),
              ],
            ),
          ),
        ),
      ),
      DragWithMenu<String>(
        data: 'row',
        subject: _subject,
        menu: _menu(),
        feedback: FBadge(child: const Text('A row')),
        child: FItem(
          prefix: const Icon(FLucideIcons.gripVertical),
          title: const Text('A row'),
          onPress: catalogPress,
        ),
      ),
    ]),
  ),
  CatalogPart(
    id: 'overlays',
    title: 'Dialogs, panels, toasts',
    about: 'A panel is a sheet on a phone, a window on a big screen.',
    shows: const {},
    opens: const {
      AppDialog,
      DialogButton,
      FloatingWindow,
      WindowTitleBar,
      SheetHeader,
      PanelHeaderText,
      PanelTitle,
      PanelFormBar,
      Grabber,
    },
    builder: (context) => CatalogStates([
      _opener(
        'Command palette',
        FLucideIcons.command,
        () => _palette(context),
        key: const Key('open-palette'),
      ),
      _opener(
        'Two sides',
        FLucideIcons.panelRight,
        () => _palette(context, beside: true),
        key: const Key('open-palette-beside'),
      ),
      _opener(
        'Pull up',
        FLucideIcons.panelBottom,
        () => unawaited(
          showPullSheet(
            context: context,
            onOpen: catalogPress,
            builder: (context, open) => Padding(
              padding: EdgeInsets.all(context.tokens.padding),
              child: Row(
                children: [
                  Expanded(child: Text('Kitchen', style: context.text.heading)),
                  ChromeButton(icon: FLucideIcons.arrowUpRight, semanticsLabel: 'Open', onPress: open),
                ],
              ),
            ),
          ),
        ),
        key: const Key('open-pull-sheet'),
      ),
      _opener('Dialog', FLucideIcons.messageSquare, () => _dialog(context), key: const Key('open-dialog')),
      _opener(
        'Message',
        FLucideIcons.triangleAlert,
        () => unawaited(
          showMessage(context, title: 'That didn’t work', message: 'The file is open in another app.'),
        ),
        key: const Key('open-message'),
      ),
      _opener(
        'Name',
        FLucideIcons.textCursorInput,
        () => unawaited(askName(context, title: 'New Folder')),
        key: const Key('open-name'),
      ),
      _opener(
        'Color',
        FLucideIcons.palette,
        () => unawaited(
          pickColor(context, title: 'Accent', initial: const Color(0xFF3B82F6), onReset: catalogPress),
        ),
        key: const Key('open-color'),
      ),
      _opener('Sheet', FLucideIcons.panelBottom, () => _sheet(context), key: const Key('open-sheet')),
      _opener('A form', FLucideIcons.squarePen, () => _form(context), key: const Key('open-form')),
      _opener('A thing', FLucideIcons.tag, () => _marked(context), key: const Key('open-marked')),
      _opener(
        'Plain sheet',
        FLucideIcons.rectangleHorizontal,
        () => unawaited(
          showAppSheet<void>(
            context: context,
            builder: (context) => Padding(
              padding: EdgeInsets.all(context.tokens.padding),
              child: const Text('A grabber on top, no title.'),
            ),
          ),
        ),
        key: const Key('open-plain-sheet'),
      ),
      _opener(
        'Notice',
        FLucideIcons.undo2,
        () => Notices.of(
          context,
        ).undo('“Roadmap” is in the trash', icon: FLucideIcons.trash2, onUndo: catalogPress),
        key: const Key('open-notice'),
      ),
      _opener('Working', FLucideIcons.loader, () {
        final done = Notices.of(context).working('Adding 3 files to Travel…');
        unawaited(Future<void>.delayed(const Duration(seconds: 2)).then((_) => done()));
      }, key: const Key('open-working')),
      _opener('Toast', FLucideIcons.bell, () => _toast(context), key: const Key('open-toast')),
    ]),
  ),
];

Widget _opener(String label, IconData icon, VoidCallback onPress, {Key? key}) => FButton(
  key: key,
  variant: .outline,
  mainAxisSize: .min,
  prefix: Icon(icon),
  onPress: onPress,
  child: Text(label),
);

List<FItemGroupMixin> _menu() => [
  FItemGroup(
    children: const [
      MenuButtons(
        buttons: [
          MenuButton(icon: FLucideIcons.search, title: 'Find', onPress: catalogPress),
          MenuButton(icon: FLucideIcons.listTree, title: 'Outline', onPress: catalogPress),
          MenuButton(icon: FLucideIcons.share, title: 'Off'),
        ],
      ),
      MenuChoices(
        choices: [
          MenuChoice(title: 'Live', name: 'Live Preview', checked: true, onPress: catalogPress),
          MenuChoice(title: 'Source', checked: false, onPress: catalogPress),
          MenuChoice(title: 'Read', name: 'Reading', checked: false, onPress: catalogPress),
        ],
      ),
    ],
  ),
  FItemGroup(
    children: [
      const MenuAction(icon: FLucideIcons.squarePen, title: 'Rename', shortcut: 'R', onPress: catalogPress),
      const MenuAction(icon: FLucideIcons.pin, title: 'Pin', checked: true, onPress: catalogPress),
      MenuSubmenu(
        icon: FLucideIcons.folder,
        title: 'Move to',
        submenu: [
          FItemGroup(
            children: const [
              MenuAction(title: 'Inbox', subtitle: '12 notes', onPress: catalogPress),
              MenuAction(title: 'Archive', onPress: catalogPress),
            ],
          ),
        ],
      ),
      const MenuAction(icon: FLucideIcons.history, title: 'No Versions'),
    ],
  ),
  FItemGroup(
    children: const [
      MenuAction(icon: FLucideIcons.trash2, title: 'Move to Trash', destructive: true, onPress: catalogPress),
    ],
  ),
];

void _palette(BuildContext context, {bool beside = false}) => unawaited(
  showCommandDialog(
    context: context,
    title: 'Search',
    hint: 'Search notes and commands',
    filters: const [CommandFilter('notes', 'Notes', cap: 50)],
    beside: beside
        ? (context, about) => Padding(
            padding: EdgeInsets.all(context.tokens.padding),
            child: Text('${about ?? ''}', style: context.text.lg.semiBold),
          )
        : null,
    results: (query) {
      final q = query.toLowerCase();
      return Stream.value([
        (
          label: 'Notes',
          entries: [
            for (final note in _notes.where((n) => n.toLowerCase().contains(q)))
              CommandEntry(
                icon: FLucideIcons.fileText,
                title: MatchedText(note, matches: MatchedText.find(note, query)),
                filters: const {'notes'},
                about: note,
                onPress: catalogPress,
              ),
          ],
        ),
        if ('sync now'.contains(q))
          (
            label: 'Commands',
            entries: [
              const CommandEntry(
                icon: FLucideIcons.refreshCw,
                title: Text('Sync Now'),
                onPress: catalogPress,
              ),
            ],
          ),
      ]);
    },
  ),
);

void _dialog(BuildContext context) => unawaited(
  showAppDialog<void>(
    context: context,
    builder: (context) => AppDialog(
      title: const Text('Move to Trash?'),
      body: const Text('“Roadmap” moves to the vault’s trash. Links to it stay as they are.'),
      actions: [
        const DialogButton.cancel(),
        DialogButton(label: 'Move', destructive: true, onPress: () => Navigator.of(context).pop()),
      ],
    ),
  ),
);

void _sheet(BuildContext context) => unawaited(
  openScrollingPanel<void>(
    context,
    title: 'A sheet',
    (close) => Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap * 1.5,
        children: [
          PanelTitle('A sheet', onBack: close),
          Text('The page behind it is dimmed.', style: context.text.mutedSm),
          FButton(onPress: close, child: const Text('Close')),
        ],
      ),
    ),
  ),
);

/// A form's page: Cancel and Add in the header.
void _form(BuildContext context) => unawaited(
  openScrollingPanel<void>(
    context,
    title: 'New Event',
    (close) => PanelTitle(
      'New Event',
      cancel: PanelAction('Cancel', (_) => close()),
      done: PanelAction('Add', (_) => close()),
    ),
  ),
);

/// A page about one thing: its colour and its name in the header.
void _marked(BuildContext context) => unawaited(
  openScrollingPanel<void>(
    context,
    title: 'Lunch with Sam',
    (close) =>
        Builder(builder: (context) => PanelTitle('Lunch with Sam', mark: context.theme.colors.primary)),
  ),
);

void _toast(BuildContext context) => showFToast(
  context: context,
  icon: const Icon(FLucideIcons.cloudUpload),
  title: const Text('Synced'),
  description: const Text('3 notes pulled, 1 pushed'),
  suffixBuilder: (context, entry) =>
      FButton(variant: .ghost, mainAxisSize: .min, onPress: entry.dismiss, child: const Text('Close')),
);
