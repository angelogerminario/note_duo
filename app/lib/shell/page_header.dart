import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../canvas/canvas.dart';
import '../design/design.dart';
import '../features/files/file_actions.dart';
import '../features/library/library.dart' show TrashMenuButton;
import '../pdf/pdf_history_buttons.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_commands.dart';
import 'edited_text.dart';
import 'history_button.dart';
import 'note_mode_button.dart';
import 'page_kind.dart';
import 'page_note_text.dart';
import 'path_breadcrumb.dart';
import 'shell_state.dart';
import 'sidebar_toggle.dart';
import 'slide_edges.dart';
import 'trash_shown.dart';

/// The bar above the page: back and forward with their history menus, the
/// path, then at the end when the note was edited, the page's own buttons (a note's mode menu), 🔍 and
/// the inspector's. The sidebar's button is first while the sidebar is away; open, it is in the
/// sidebar's own top row ([SidebarToggle]). forui's small ghost icon buttons. On a note, a canvas or a
/// PDF 🔍 opens find in this page, in a box over it (`FindBox`); elsewhere the quick switcher (⌘O).
///
/// Home has no bar: its buttons are at the ends of the tabs' row (`TabStrip`).
///
/// With two sides, the one you are in has them all, the inspector's button too: one of each on
/// screen, always within reach. The other side's bar ([focused] false) keeps only the path;
/// a press on it is only a press on that side, whose tools come back under it.
class PageHeader extends ConsumerWidget {
  const PageHeader({super.key, required this.session, required this.tab, this.focused = true});

  final VaultSession session;
  final WorkspaceTab tab;

  /// Its side is the one you are in (or the only one).
  final bool focused;

  /// The least width a bar says when the note was edited at: the path comes first.
  static const _editedFrom = 560.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
    height: context.tokens.metrics.headerHeight,
    child: ValueListenableBuilder(
      valueListenable: SlideEdges.sidebarBesideOf(context),
      builder: (context, beside, _) => LayoutBuilder(
        builder: (context, box) => _bar(
          context,
          ref,
          toggles: focused && !beside,
          edited: focused && box.maxWidth >= _editedFrom * context.tokens.scaling,
        ),
      ),
    ),
  );

  Widget _bar(BuildContext context, WidgetRef ref, {required bool toggles, required bool edited}) {
    final gap = context.tokens.gap / 2;
    final muted = context.tokens.barMuted;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gap),
      child: Row(
        children: [
          Expanded(
            child: AtEdge(
              button: toggles ? SidebarToggle.widthOf(context) : 0,
              child: Row(
                children: [
                  if (toggles) const SidebarToggle(),
                  if (focused) ...[
                    HistoryButton(tab: tab, forward: false),
                    HistoryButton(tab: tab, forward: true),
                  ],
                  SizedBox(width: focused ? gap : gap * 2),
                  Expanded(
                    key: const ValueKey('path'),
                    child: IgnorePointer(
                      ignoring: !focused,
                      child: PathBreadcrumb(session: session, destination: tab.destination, muted: muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PageNoteText(
                note: ref.watch(pageNoteProvider(tab.current.id)),
                padding: EdgeInsets.symmetric(horizontal: gap),
                color: muted,
              ),
              if (tab.destination case NoteDestination(:final path) when edited)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: gap * 2),
                  child: EditedText(
                    key: const Key('note-edited'),
                    path: path,
                    short: true,
                    style: context.text.sm.copyWith(color: muted),
                  ),
                ),
              if (focused) ..._tools(ref),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _tools(WidgetRef ref) => [
    if (tab.destination case CanvasDestination(:final path)) CanvasHistoryButtons(path: path),
    if (PageKind.of(tab.destination) == PageKind.pdf) PdfHistoryButtons(path: tab.destination.path!),
    if (tab.destination case FileDestination(:final path)) FileShareButton(path: path),
    if (PageKind.of(tab.destination) == PageKind.picture && !session.readOnly)
      _TrashButton(path: tab.destination.path!),
    if (tab.destination is TrashDestination) const TrashMenuButton(),
    if (tab.destination case NoteDestination(:final path)) NoteModeButton(path: path),
    PageSearchButton(finds: PageKind.of(tab.destination).finds),
    const InspectorToggle(),
  ];
}

/// 🔍: find in the page, the quick switcher where there is nothing to find in.
class PageSearchButton extends ConsumerWidget {
  const PageSearchButton({super.key, this.finds = false});

  /// The page has find.
  final bool finds;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChromeButton(
    key: const Key('open-quick-switcher'),
    icon: AppIcons.search,
    semanticsLabel: finds ? 'Find in Page' : 'Search',
    onPress: () => findInPage(context, ref),
  );
}

/// The inspector's button.
class InspectorToggle extends ConsumerWidget {
  const InspectorToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChromeButton(
    key: const Key('toggle-inspector'),
    icon: AppIcons.sidePanel,
    semanticsLabel: 'Side Panel',
    onPress: () => ref.read(shellProvider.notifier).toggleInspector(),
  );
}

class _TrashButton extends ConsumerWidget {
  const _TrashButton({required this.path});

  final VaultPath path;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChromeButton(
    key: const Key('picture-trash'),
    icon: AppIcons.delete,
    semanticsLabel: 'Move to Trash',
    onPress: () => unawaited(trashShown(context, ref, path)),
  );
}
