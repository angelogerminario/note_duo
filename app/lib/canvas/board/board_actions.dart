import 'dart:async';

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;
import 'package:vault/vault.dart';

import '../../design/app_icons.dart';
import '../../workspace/page_menu.dart';
import '../cards/web_page.dart' show isWebAddress;
import '../recording/canvas_recordings.dart';
import 'board_adds.dart';
import 'board_controller.dart';
import 'link_prompt.dart';

/// The board's host for its toolbar (its selection page too) and menu: what it needs of the
/// board's widget (pickers, the page's menu, the recordings) and its [commands]
/// ([BoardController]); here what needs a `BuildContext` (adding a note or a link, the board's
/// menu, opening a card).
mixin BoardActions<T extends StatefulWidget> on State<T> implements BoardView {
  Future<VaultPath?> Function(BuildContext context)? get pickFile;

  /// Picks an image of the vault (a paper canvas's Image… paper); null: none offered.
  Future<VaultPath?> Function(BuildContext context)? get pickImage;

  /// Opens a file card's file in a tab (null: this board can't).
  ValueChanged<VaultPath>? get openFile;

  /// The canvas's recordings (the toolbar's record button); null: none.
  CanvasRecordings? get recordings;

  /// The page's additions to a phone's ⋯ menu (the canvas's settings, internal 1201); null: none.
  PageMenu? get pageMenu;

  /// The board's commands (the toolbar's, the menu's, the keys').
  late final BoardController commands = BoardController(this);

  CanvasPoint get viewCenter => commands.viewCenter;

  /// Opens [node]: a file card's file in a tab, a web card's page in the browser.
  void open(CanvasNode node) {
    switch (node.content) {
      case FileContent(:final path):
        endEditing();
        openFile?.call(VaultPath(path));
      case LinkContent(:final url) when isWebAddress(url):
        unawaited(launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication));
      default:
    }
  }

  // MARK: Adding

  Future<void> addNote({CanvasPoint? at}) async {
    final path = await pickFile?.call(context);
    if (path != null && mounted) commands.add(fileCardAt(at ?? viewCenter, path.value));
  }

  Future<void> addLink({CanvasPoint? at}) async {
    final url = await askForLink(context);
    if (url != null && mounted) commands.add(linkCardAt(at ?? viewCenter, url));
  }

  // MARK: The board's menu

  /// The menu of the empty board at [local] (a right click, or a long press let go of without
  /// moving): add a card there, paste there, select all, zoom to fit.
  void showBoardMenu(Offset local) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final w = viewport.toWorld(local);
    final at = CanvasPoint(w.dx, w.dy);
    final editable = document.canEdit;
    unawaited(
      showMenuOverlay(
        context: context,
        position: box.localToGlobal(local) & Size.zero,
        menu: [
          if (editable)
            FItemGroup(
              children: [
                _item('board-menu-text', FLucideIcons.type, 'Add Text Card', () => newText(at)),
                if (pickFile != null)
                  _item('board-menu-note', AppIcons.note, 'Add Note or File…', () => addNote(at: at)),
                _item('board-menu-link', FLucideIcons.globe, 'Add Web Page…', () => addLink(at: at)),
              ],
            ),
          FItemGroup(
            children: [
              if (editable)
                _item('board-menu-paste', AppIcons.paste, 'Paste', () => commands.paste(at: at)),
              _item('board-menu-select-all', FLucideIcons.squareCheck, 'Select All', commands.selectAll),
            ],
          ),
          FItemGroup(
            children: [_item('board-menu-fit', FLucideIcons.maximize, 'Zoom to Fit', commands.zoomToFit)],
          ),
        ],
      ),
    );
  }
}

/// A menu row with an icon.
MenuAction _item(String key, IconData icon, String label, VoidCallback run) =>
    MenuAction(key: Key(key), icon: icon, title: label, onPress: run);
