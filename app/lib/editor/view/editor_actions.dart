import 'package:duo_ui/duo_ui.dart' show mainKey, systemKey, usesCtrlKeys, withCtrlToo;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../model/editor_doc.dart';
import '../model/motion.dart';
import '../model/table_input.dart' show CellKey;
import '../model/text_sel.dart';
import 'editor_names.dart';

/// What hardware keys (and macOS selectors) can ask of the editor.
abstract interface class EditorCommands {
  EditorDoc get doc;

  /// Whether the note itself has the focus; not while a field inside it (a table's cell) is
  /// being edited.
  bool get hasFocus;
  void select(TextSel selection, {bool pin, bool keepGoal, bool reveal});
  void moveVertically(bool forward, {required bool extend});

  /// The end (or start) of the line [head] is on as one sees it, a wrapped paragraph's too;
  /// [collapsed]: for a caret there.
  int lineEdge(int head, bool forward, {bool collapsed});

  /// Page Up and Page Down: the caret a page on; or only the page, as on the Mac.
  void movePage(bool forward, {required bool extend});
  void scrollPage(bool forward);

  /// The page to the note's start or end, the caret left where it is.
  void scrollToEdge(bool forward);

  /// The letters around the caret change places (⌃T).
  void transpose();
  void deleteSelectionOr(int Function(int head) other, {required bool forward});
  void replaceSelection(String text);

  /// Text as text; images and files as embeds.
  Future<void> paste();

  /// The selection's Markdown to the pasteboard; [cut]: and out of the note.
  void copy({bool cut});

  /// [command] through `EditEngine`; false when it doesn't apply here. In a code block a line isn't
  /// turned into another kind, except by the block's own menu ([ofBlock]).
  bool runCommand(EditCommand command, {bool ofBlock = false});

  /// The block index of the grid table the caret is in (internal EDITOR §6), or null.
  int? get caretTable;

  /// [key] in the caret's grid table; false out of one.
  bool cellCommand(CellKey key);

  /// The caret out of its grid table, after it; false out of one.
  bool leaveCaretTable();

  /// The note's undo history (internal EDITOR §5): ⌘Z and ⇧⌘Z.
  void undo();
  void redo();
}

/// An `EditEngine` command from a hardware key; [orType] is typed when it doesn't apply (Tab
/// outside a list inserts a tab).
class EngineCommandIntent extends Intent {
  const EngineCommandIntent(this.command, {this.orType});
  final EditCommand command;
  final String? orType;
}

/// Move a block: ⌥⌘↑ and ⌥⌘↓; Alt+↑ and Alt+↓ on Windows and Linux, whose desktops keep
/// Ctrl+Alt and an arrow to themselves.
SingleActivator get moveBlockUpKey => systemKey(
  const SingleActivator(LogicalKeyboardKey.arrowUp, meta: true, alt: true),
  other: const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true),
);
SingleActivator get moveBlockDownKey => systemKey(
  const SingleActivator(LogicalKeyboardKey.arrowDown, meta: true, alt: true),
  other: const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true),
);

/// The editor's own keys: ⌘'s on the Mac and on an iPad's keyboard, Ctrl's on Windows and Linux,
/// both on Android.
Map<ShortcutActivator, Intent> get editorKeys => _editorKeys[defaultTargetPlatform] ??= withCtrlToo({
  const SingleActivator(LogicalKeyboardKey.tab): const EngineCommandIntent(Indent(), orType: '\t'),
  const SingleActivator(LogicalKeyboardKey.tab, shift: true): const EngineCommandIntent(Outdent()),
  mainKey(LogicalKeyboardKey.enter): const EngineCommandIntent(ToggleTask()),
  moveBlockUpKey: const EngineCommandIntent(MoveBlockUp()),
  moveBlockDownKey: const EngineCommandIntent(MoveBlockDown()),
  // Inline styles (internal PARITY M1). ⌘⇧H is Home.
  mainKey(LogicalKeyboardKey.keyB): const EngineCommandIntent(ToggleInline(InlineStyle.bold)),
  mainKey(LogicalKeyboardKey.keyI): const EngineCommandIntent(ToggleInline(InlineStyle.italic)),
  mainKey(LogicalKeyboardKey.keyX, shift: true): const EngineCommandIntent(
    ToggleInline(InlineStyle.strikethrough),
  ),
  mainKey(LogicalKeyboardKey.keyE): const EngineCommandIntent(ToggleInline(InlineStyle.code)),
  mainKey(LogicalKeyboardKey.keyM, shift: true): const EngineCommandIntent(
    ToggleInline(InlineStyle.highlight),
  ),
  // The line's kind: ⌥⌘0 text, ⌥⌘1–6 headings. Not where Ctrl+Alt types letters (AltGr).
  if (!usesCtrlKeys(defaultTargetPlatform))
    for (final (i, name) in EditorName.headings.indexed)
      SingleActivator(_digits[i], meta: true, alt: true): EngineCommandIntent(TurnInto(name.block!)),
  mainKey(LogicalKeyboardKey.keyK): const EngineCommandIntent(InsertLink()),
  // In a grid table's cell only (else the keyboard's own): a line break in the cell, out.
  const SingleActivator(LogicalKeyboardKey.enter, shift: true): const CellKeyIntent(CellKey.lineBreak),
  const SingleActivator(LogicalKeyboardKey.numpadEnter, shift: true): const CellKeyIntent(CellKey.lineBreak),
  const SingleActivator(LogicalKeyboardKey.escape): const CellKeyIntent(null),
});

const _digits = [
  LogicalKeyboardKey.digit0,
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
];

final _editorKeys = <TargetPlatform, Map<ShortcutActivator, Intent>>{};

/// A key that only means something in a grid table's cell ([key] null: out of the table).
class CellKeyIntent extends Intent {
  const CellKeyIntent(this.key);
  final CellKey? key;
}

/// Maps Flutter's text-editing intents (DefaultTextEditingShortcuts) onto the editor.
class EditorActions extends StatelessWidget {
  const EditorActions({super.key, required this.commands, required this.child});
  final EditorCommands commands;
  final Widget child;

  /// As `EditableText` moves it: from the selection's head; back over where the selection began, some
  /// (⌥⇧←) stop there first.
  void _move(DirectionalCaretMovementIntent intent, int Function(int head) step) {
    final s = commands.doc.selection, head = step(s.head);
    final crosses = intent.collapseAtReversal && (s.anchor - s.head) * (s.anchor - head) < 0;
    commands.select(
      intent.collapseSelection ? TextSel.collapsed(head) : TextSel(s.anchor, crosses ? s.anchor : head),
    );
  }

  /// ← and →: with something selected, to its edge.
  void _moveByCharacter(ExtendSelectionByCharacterIntent i) {
    final s = commands.doc.selection;
    if (i.collapseSelection && !s.isCollapsed) {
      return commands.select(TextSel.collapsed(i.forward ? s.end : s.start));
    }
    _move(i, (h) => charStep(commands.doc, h, i.forward));
  }

  /// The selection grown to [edge], its other end kept (the Mac's ⇧⌘ and an arrow).
  void _expand(bool forward, int Function(int from) edge) {
    final s = commands.doc.selection;
    commands.select(forward ? TextSel(s.start, edge(s.end)) : TextSel(s.end, edge(s.start)));
  }

  /// Where ⌘⌫ deletes to: the line's start; there already, one character more on a wrapped line.
  int _deleteEdge(int head, bool forward) {
    final edge = commands.lineEdge(head, forward, collapsed: false);
    final (from, to) = commands.doc.lineAround(head);
    return edge == head && head != (forward ? to : from) ? charStep(commands.doc, head, forward) : edge;
  }

  @override
  Widget build(BuildContext context) {
    final doc = commands.doc;
    Action<T> on<T extends Intent>(void Function(T intent) f) => _NoteAction<T>(commands, f);
    return Shortcuts(
      shortcuts: editorKeys,
      child: Actions(
        actions: {
          EngineCommandIntent: on<EngineCommandIntent>((i) {
            if (!commands.runCommand(i.command) && i.orType != null) commands.replaceSelection(i.orType!);
          }),
          CellKeyIntent: _CellKeyAction(commands),
          ExtendSelectionByCharacterIntent: on<ExtendSelectionByCharacterIntent>(_moveByCharacter),
          ExtendSelectionToNextWordBoundaryIntent: on<ExtendSelectionToNextWordBoundaryIntent>(
            (i) => _move(i, (h) => wordStep(doc, h, i.forward)),
          ),
          ExtendSelectionToNextWordBoundaryOrCaretLocationIntent:
              on<ExtendSelectionToNextWordBoundaryOrCaretLocationIntent>(
                (i) => _move(i, (h) => wordStep(doc, h, i.forward)),
              ),
          ExtendSelectionToLineBreakIntent: on<ExtendSelectionToLineBreakIntent>(
            (i) => _move(i, (h) => commands.lineEdge(h, i.forward, collapsed: i.collapseSelection)),
          ),
          ExtendSelectionToDocumentBoundaryIntent: on<ExtendSelectionToDocumentBoundaryIntent>(
            (i) => _move(i, (_) => i.forward ? doc.text.length : 0),
          ),
          ExtendSelectionVerticallyToAdjacentLineIntent: on<ExtendSelectionVerticallyToAdjacentLineIntent>(
            (i) => commands.moveVertically(i.forward, extend: !i.collapseSelection),
          ),
          ExtendSelectionVerticallyToAdjacentPageIntent: on<ExtendSelectionVerticallyToAdjacentPageIntent>(
            (i) => commands.movePage(i.forward, extend: !i.collapseSelection),
          ),
          ExtendSelectionToNextParagraphBoundaryIntent: on<ExtendSelectionToNextParagraphBoundaryIntent>(
            (i) => _move(i, (h) => paragraphStep(doc, h, i.forward)),
          ),
          ExtendSelectionToNextParagraphBoundaryOrCaretLocationIntent:
              on<ExtendSelectionToNextParagraphBoundaryOrCaretLocationIntent>(
                (i) => _move(i, (h) => paragraphStep(doc, h, i.forward)),
              ),
          ExpandSelectionToLineBreakIntent: on<ExpandSelectionToLineBreakIntent>(
            (i) => _expand(i.forward, (h) => commands.lineEdge(h, i.forward, collapsed: false)),
          ),
          ExpandSelectionToDocumentBoundaryIntent: on<ExpandSelectionToDocumentBoundaryIntent>(
            (i) => _expand(i.forward, (_) => i.forward ? doc.text.length : 0),
          ),
          ScrollIntent: on<ScrollIntent>((i) {
            if (axisDirectionToAxis(i.direction) == Axis.vertical) {
              commands.scrollPage(i.direction == AxisDirection.down);
            }
          }),
          ScrollToDocumentBoundaryIntent: on<ScrollToDocumentBoundaryIntent>(
            (i) => commands.scrollToEdge(i.forward),
          ),
          TransposeCharactersIntent: on<TransposeCharactersIntent>((_) => commands.transpose()),
          DeleteCharacterIntent: on<DeleteCharacterIntent>(
            (i) => commands.deleteSelectionOr((h) => charStep(doc, h, i.forward), forward: i.forward),
          ),
          DeleteToNextWordBoundaryIntent: on<DeleteToNextWordBoundaryIntent>(
            (i) => commands.deleteSelectionOr((h) => wordStep(doc, h, i.forward), forward: i.forward),
          ),
          DeleteToLineBreakIntent: on<DeleteToLineBreakIntent>(
            (i) => commands.deleteSelectionOr((h) => _deleteEdge(h, i.forward), forward: i.forward),
          ),
          SelectAllTextIntent: on<SelectAllTextIntent>((_) => commands.select(TextSel(0, doc.text.length))),
          CopySelectionTextIntent: on<CopySelectionTextIntent>((i) {
            commands.copy(cut: i.collapseSelection);
          }),
          UndoTextIntent: on<UndoTextIntent>((_) => commands.undo()),
          RedoTextIntent: on<RedoTextIntent>((_) => commands.redo()),
          PasteTextIntent: on<PasteTextIntent>((_) => commands.paste()),
        },
        child: child,
      ),
    );
  }
}

/// One of the note's key actions, run while the note itself has the focus. A text field inside
/// the note (a table's cell) looks up its editing actions (Backspace, ⌘A, ⌘C…) through its
/// ancestors first (`Action.overridable`) and would run the note's (Backspace
/// deleted in the note and the cell); then this hands the key back to the
/// field's own action ([callingAction], Flutter's pattern for an override).
class _NoteAction<T extends Intent> extends Action<T> {
  _NoteAction(this.commands, this.run);

  final EditorCommands commands;
  final void Function(T intent) run;

  @override
  bool get isActionEnabled => commands.hasFocus || (callingAction?.isActionEnabled ?? false);

  @override
  bool isEnabled(T intent) => commands.hasFocus || (callingAction?.isEnabled(intent) ?? false);

  @override
  bool consumesKey(T intent) => commands.hasFocus || (callingAction?.consumesKey(intent) ?? false);

  @override
  Object? invoke(T intent) {
    if (!commands.hasFocus) return callingAction?.invoke(intent);
    run(intent);
    return null;
  }
}

/// A grid table's own key: enabled only with the caret in one, else the key goes on to the
/// keyboard (Shift-Return a new line, Escape whatever else takes it).
class _CellKeyAction extends Action<CellKeyIntent> {
  _CellKeyAction(this.commands);

  final EditorCommands commands;

  @override
  bool isEnabled(CellKeyIntent intent) => commands.hasFocus && commands.caretTable != null;

  @override
  Object? invoke(CellKeyIntent intent) => switch (intent.key) {
    final key? => commands.cellCommand(key),
    null => commands.leaveCaretTable(),
  };
}
