import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart' show BlockKind, Footnote;

import '../../design/design.dart';
import '../model/editor_link.dart';
import '../model/text_sel.dart';
import 'block_hits.dart';
import 'block_line.dart';
import 'editor_gestures.dart';
import 'link_host.dart';
import 'link_menu.dart';
import 'link_sheet.dart';
import 'note_editor.dart';

/// Links in the editor (internal PARITY M8, M36): a tap opens one, unless the caret is in it (it is
/// being edited: a tap there places the caret); a long press shows its preview and actions.
/// Opening goes through [NoteEditor.links]; a footnote's mark shows its text.
mixin EditorLinks on State<NoteEditor> implements GestureHost {
  Iterable<BlockLineState> get lineViews;
  Rect? caretRect(int offset);

  @override
  EditorLink? linkAt(Offset global) {
    if (widget.links == null) return null;
    final link = linkAmong(lineViews, global);
    final s = doc.selection;
    if (link == null || (hasFocus && s.isCollapsed && link.touches(s.head))) return null;
    return link;
  }

  @override
  void openLink(EditorLink link, {LinkPlace place = LinkPlace.tap}) {
    if (link.target case FootnoteLinkTarget(:final footnote)) return _showFootnote(link, footnote);
    chrome.hideMenu();
    widget.links?.open(link.target, place: place, link: _boundsOf(link));
  }

  /// Where [link]'s words are on the screen, asked for later; the first line's of a longer one.
  Rect? Function() _boundsOf(EditorLink link) => () {
    if (!mounted) return null;
    final from = caretRect(link.from), to = caretRect(link.to);
    if (from == null || to == null) return null;
    return from.top == to.top ? from.expandToInclude(to) : from;
  };

  @override
  void showLinkMenu(EditorLink link, Offset at) {
    final host = widget.links;
    if (host == null) return;
    if (link.target case FootnoteLinkTarget(:final footnote)) return _showFootnote(link, footnote);
    chrome.hideMenu();
    void edit() {
      focus();
      select(TextSel.collapsed(_editOffset(link)), pin: true);
    }

    final onEdit = canEdit ? edit : null;
    if (link.target case final WikiLinkTarget target when menusAreSheets(context)) {
      return _showNote(target, host, at, link, onEdit).ignore();
    }
    _showMenu(link, host, at, onEdit);
  }

  /// A phone's held link: the note as a sheet; the menu for a note that isn't there yet and for
  /// other files.
  Future<void> _showNote(
    WikiLinkTarget target,
    LinkHost host,
    Offset at,
    EditorLink link,
    VoidCallback? onEdit,
  ) async {
    final preview = await host.preview(target);
    if (!mounted) return;
    if (preview.text == null) return _showMenu(link, host, at, onEdit);
    await showLinkSheet(context: context, target: target, preview: preview, host: host, onEdit: onEdit);
  }

  void _showMenu(EditorLink link, LinkHost host, Offset at, VoidCallback? onEdit) {
    showMenuOverlay(
      context: context,
      position: at & Size.zero,
      menu: linkMenu(
        link: link,
        host: host,
        tabs: offersTabs(context),
        onBeside: host.hasRoomBeside
            ? () => host.open(link.target, place: LinkPlace.beside, link: _boundsOf(link))
            : null,
        onEdit: onEdit,
      ),
    );
  }

  /// A footnote's text by its mark, over or under its line; Edit Footnote puts the caret at the end
  /// of its definition's line (an inline one: at the start of its text).
  void _showFootnote(EditorLink link, Footnote footnote) {
    chrome.hideMenu();
    final from = caretRect(link.from), to = caretRect(link.to);
    if (from == null || to == null) return;
    final at = _footnoteOffset(link, footnote);
    showMenuOverlay(
      context: context,
      position: from.top == to.top ? from.expandToInclude(to) : to,
      menu: footnoteMenu(
        footnote,
        onEdit: canEdit && at != null
            ? () {
                focus();
                select(TextSel.collapsed(at));
              }
            : null,
      ),
    ).ignore();
  }

  int? _footnoteOffset(EditorLink link, Footnote footnote) {
    final label = footnote.label;
    if (label == null) return link.from + '^['.length;
    for (final b in doc.blocks) {
      if (b.kind == BlockKind.footnote && b.block.label!.toLowerCase() == label.toLowerCase()) {
        return b.contentEnd;
      }
    }
    return null;
  }

  /// Where Edit Link puts the caret: inside the link's text, after its opening marker.
  int _editOffset(EditorLink link) {
    final text = doc.text;
    for (final opener in const ['![[', '[[', '![', '[', '<', '#']) {
      if (text.startsWith(opener, link.from)) return link.from + opener.length;
    }
    return link.from;
  }
}
