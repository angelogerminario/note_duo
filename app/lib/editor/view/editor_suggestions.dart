import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import '../document/text_buffer.dart';
import '../model/keyboard_rules.dart';
import '../model/table_input.dart' show tableGuard;
import 'editor_actions.dart';
import 'editor_names.dart';
import 'link_host.dart';
import 'note_editor.dart';
import 'selection_chrome.dart';
import 'suggestion_menu.dart';

/// Menus at the caret: `/` at a word start offers the templates (internal PARITY B1), `[[` the vault's notes
/// and `#` its tags, filtered as the query grows. Return (on any keyboard), Tab or a tap inserts
/// the chosen one in place of the query; ↑↓ choose; Escape closes it until the next trigger. The
/// keyboard stays with the note.
mixin EditorSuggestions on State<NoteEditor> {
  TextBuffer get document;
  bool get canEdit;
  bool get hasFocus;
  SelectionChrome get chrome;
  Rect? caretRect(int offset);
  Rect? localCaretRect(int offset);
  void edited();
  bool get canAttach;
  bool get canTakePhoto;
  Future<void> pickImages();
  Future<void> takePhoto();
  Future<void> newCanvas();
  Future<void> embedCanvas();

  /// The block index of the grid table the caret is in, or null.
  EditorCommands get commands;

  /// Drawings are not in the app (internal PARITY D1); images and canvases need a vault to write to.
  static const _attachments = {SlashKind.image, SlashKind.newCanvas, SlashKind.embedCanvas};

  AutocompleteContext? _context;
  List<SlashItem> _slash = const [];
  List<LinkSuggestion> _found = const []; // notes or tags, for [_asked]
  AutocompleteContext? _asked; // what [_found] answers (or is being loaded for)
  int _selected = 0;
  int? _dismissed; // the trigger Escape closed: it stays closed until the caret leaves it
  Rect? _local, _global; // the caret, in its block and on screen

  int get _count => _context?.kind == AutocompleteKind.slash ? _slash.length : _found.length;

  bool get suggesting => _context != null && _count > 0;

  /// The menu for the caret as the note is now (each build: the text or the selection changed).
  void updateSuggestions() {
    final s = document.doc.selection;
    final ctx = canEdit && hasFocus && s.isCollapsed
        ? document.engine.autocomplete(document.doc.text, s.head)
        : null;
    if (ctx == null) _dismissed = _asked = null;
    final links = widget.links;
    if (ctx == null ||
        ctx.triggerRange.start == _dismissed ||
        (ctx.kind != AutocompleteKind.slash && links == null) ||
        // A grid table's cell takes no blocks (internal EDITOR §6): links and tags only.
        (ctx.kind == AutocompleteKind.slash && commands.caretTable != null)) {
      _context = null;
      return;
    }
    if (ctx != _context) _selected = 0;
    _context = ctx;
    if (ctx.kind == AutocompleteKind.slash) {
      _slash = _grouped(filterSlashItems(slashCatalog(), ctx.query));
    } else if (ctx != _asked) {
      unawaited(_load(links!, ctx));
    }
  }

  /// Asks the vault for [ctx]'s notes or tags; the menu keeps the last answer meanwhile (for
  /// the same trigger: another one starts empty).
  Future<void> _load(LinkHost links, AutocompleteContext ctx) async {
    if (_asked?.kind != ctx.kind || _asked?.triggerRange.start != ctx.triggerRange.start) _found = const [];
    _asked = ctx;
    final found = ctx.kind == AutocompleteKind.tag
        ? await links.suggestTags(ctx.query)
        : await links.suggestLinks(ctx.query);
    if (!mounted || _asked != ctx) return;
    setState(() {
      _found = found;
      _selected = _selected.clamp(0, math.max(0, found.length - 1));
    });
  }

  /// After layout: where the menu goes. True when that moved (rebuild).
  bool measureSuggestions() {
    final head = document.doc.selection.head;
    final local = suggesting ? localCaretRect(head) : null;
    final global = suggesting ? caretRect(head) : null;
    if (local == _local && global == _global) return false;
    _local = local;
    _global = global;
    return true;
  }

  /// ↑↓ choose, Return and Tab insert, Escape closes (hardware keyboards; before the editor's
  /// own shortcuts).
  KeyEventResult suggestionKey(FocusNode node, KeyEvent event) {
    if (!suggesting || event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) {
      final step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      setState(() => _selected = (_selected + step) % _count);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.tab) {
      if (event is KeyDownEvent) chooseSuggestion(_selected);
    } else if (key == LogicalKeyboardKey.escape) {
      setState(() {
        _dismissed = _context!.triggerRange.start;
        _context = null;
      });
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Return on the on-screen keyboard (a typed `\n`) while the menu is open: the chosen item.
  bool suggestionReturn(int from, int to, String insert) {
    if (!suggesting || insert != '\n' || from != to) return false;
    chooseSuggestion(_selected);
    return true;
  }

  void chooseSuggestion(int index) {
    final ctx = _context;
    if (ctx == null || index >= _count) return;
    if (ctx.kind == AutocompleteKind.slash) {
      insertTemplate(_slash[index].template, replacing: ctx.triggerRange);
      return;
    }
    final doc = document.doc;
    final command = commandEdit(doc, document.engine, ApplySuggestion(ctx, _found[index].insert));
    final edit = command == null ? null : tableGuard(doc, command, across: false);
    if (edit == null || document.apply(edit) == null) return;
    edited();
  }

  /// [template] in place of [replacing] (the `/query`), or at the caret (the toolbar's ＋).
  void insertTemplate(SlashTemplate template, {SourceRange? replacing}) {
    final at = replacing ?? SourceRange.at(document.doc.selection.end);
    // A cell takes no blocks, nor does a code block.
    if (commands.caretTable != null || document.doc.blockAt(at.start).block.isVerbatim) return;
    final edit = commandEdit(document.doc, document.engine, InsertTemplate(template, at));
    if (edit == null || document.apply(edit) == null) return;
    edited();
    // These leave the caret where what they make goes.
    switch (template.kind) {
      case SlashKind.image:
        unawaited(pickImages());
      case SlashKind.camera:
        unawaited(takePhoto());
      case SlashKind.newCanvas:
        unawaited(newCanvas());
      case SlashKind.embedCanvas:
        unawaited(embedCanvas());
      case _:
    }
  }

  /// The menu, below the caret when it fits (over the keyboard's top), else above.
  Widget? suggestionPopover(BuildContext context) {
    final local = _local, global = _global;
    if (!suggesting || local == null || global == null) return null;
    final media = MediaQuery.of(context);
    final top = media.padding.top + 8;
    final bottom = media.size.height - math.max(media.viewInsets.bottom, media.padding.bottom) - 8;
    final below = bottom - global.bottom - 4, above = global.top - top - 4;
    final down = below >= 200 || below >= above;
    final width = SuggestionMenu.width * context.tokens.scaling;
    final dx = math.min(0.0, media.size.width - 8 - global.left - width);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: chrome.endLink,
        showWhenUnlinked: false,
        followerAnchor: down ? Alignment.topLeft : Alignment.bottomLeft,
        offset: down ? local.bottomLeft + Offset(dx, 4) : local.topLeft + Offset(dx, -4),
        child: SuggestionMenu(
          items: _context!.kind == AutocompleteKind.slash
              ? [for (final item in _slash) _suggestion(item, context.tokens.named)]
              : [
                  for (final f in _found)
                    Suggestion(
                      f.title,
                      _context!.kind == AutocompleteKind.tag ? AppIcons.tag : AppIcons.note,
                      detail: f.detail,
                    ),
                ],
          selected: _selected,
          maxHeight: (down ? below : above).clamp(80.0, 320.0),
          onChoose: chooseSuggestion,
        ),
      ),
    );
  }

  /// What the `/` menu offers this note: no drawings (internal PARITY D1); images and canvases only
  /// where the vault can be written; Camera only where there is a camera too.
  List<SlashItem> slashCatalog() {
    final now = DateTime.now();
    return [
      for (final item in slashItems(LocalDate(now.year, now.month, now.day)))
        if (item.template.kind != SlashKind.drawing &&
            (canAttach || !_attachments.contains(item.template.kind)) &&
            (canTakePhoto || item.template.kind != SlashKind.camera))
          item,
    ];
  }
}

/// [items] grouped by section in the order the sections first appear (the best match first).
List<SlashItem> _grouped(List<SlashItem> items) {
  final groups = <SlashGroup>[];
  for (final item in items) {
    if (!groups.contains(item.group)) groups.add(item.group);
  }
  return [
    for (final group in groups)
      for (final item in items)
        if (item.group == group) item,
  ];
}

Suggestion _suggestion(SlashItem item, NamedColors named) => Suggestion(
  item.title,
  _icon(item.template, named),
  section: switch (item.group) {
    SlashGroup.text => 'Text',
    SlashGroup.lists => 'Lists',
    SlashGroup.blocks => 'Blocks',
    SlashGroup.callouts => 'Callouts',
    SlashGroup.media => 'Media',
    SlashGroup.insert => 'Insert',
  },
);

/// A template's icon in the `/` menu: its thing's; a callout's, its kind's, as the note draws it.
IconData _icon(SlashTemplate t, NamedColors named) =>
    t.kind == SlashKind.callout ? calloutStyle(t.name ?? 'note', named).icon : EditorName.of(t).icon;
