import '../blocks/source_block.dart';
import '../source_range.dart';
import 'autocomplete.dart' as ac;
import 'block_commands.dart' as blocks;
import 'edit_command.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'elements.dart' as elements;
import 'formats.dart';
import 'inline_commands.dart' as inline;
import 'lists.dart' as lists;
import 'tasks.dart' as tasks;
import 'templates.dart' as templates;
import 'turn_into.dart' as turn;
import 'typing.dart' as typing;
import 'units.dart';

/// Pure, stateless editing commands over a note's text.
///
/// ```dart
/// final r = const EditEngine().apply(const ToggleInline(InlineStyle.bold), text, selection);
/// if (r != null) { text = r.applyTo(text); selection = r.selection; }
/// ```
/// Null means "not applicable here: do the default thing".
final class EditEngine {
  const EditEngine({this.settings = const EditorSettings()});

  final EditorSettings settings;

  EditResult? apply(EditCommand command, String text, SourceRange selection) {
    final src = EditSource(text);
    final start = selection.start.clamp(0, src.length);
    final sel = SourceRange(start, selection.end.clamp(start, src.length));
    return switch (command) {
      ToggleInline(:final style) => inline.toggleInline(style, src, sel),
      InsertLink(:final url) => inline.insertLink(url, src, sel),
      InsertNewline() => lists.insertNewline(src, sel, settings),
      Indent() => lists.shiftLists(src, sel, settings, outdent: false),
      Outdent() => lists.shiftLists(src, sel, settings, outdent: true),
      Typed(:final text) => typing.typed(text, src, sel, settings),
      Backspace() => typing.backspace(src, sel),
      ToggleTask() => tasks.toggleTask(src, sel),
      CycleTaskStatus() => tasks.cycleTask(src, sel),
      SetTaskStatus(:final state) => tasks.setTaskState(state, src, sel),
      TurnInto(:final type) => turn.turnInto(type, src, sel),
      MoveBlockUp() => blocks.moveBlock(src, sel, up: true),
      MoveBlockDown() => blocks.moveBlock(src, sel, up: false),
      DuplicateBlock() => blocks.duplicateBlock(src, sel),
      DeleteBlock() => blocks.deleteBlock(src, sel),
      SelectBlock() => blocks.selectBlock(src, sel),
      UnwrapElement() => elements.unwrapElement(src, sel),
      RemoveElement() => elements.removeElement(src, sel),
      SetCalloutType(:final type) => elements.setCalloutType(type, src, sel),
      MoveBlock(:final from, :final to) => blocks.dragBlock(from, to, src),
      InsertTemplate(:final template, :final replacing) => templates.insertTemplate(template, replacing, src),
      ApplySuggestion(:final context, :final insertText, :final keepOpen) => ac.applySuggestion(
        context,
        insertText,
        keepOpen,
        src,
      ),
    };
  }

  /// What [selection] already is (the toolbar's lit buttons). [blocks]: [text]'s blocks when
  /// the caller has them (the editor), else they are split here.
  ActiveFormats formats(String text, SourceRange selection, {List<SourceBlock>? blocks}) {
    final src = EditSource(text, blocks: blocks);
    final start = selection.start.clamp(0, src.length);
    return formatsAt(src, SourceRange(start, selection.end.clamp(start, src.length)));
  }

  /// The autocomplete trigger at [caret]; null dismisses the popover.
  ac.AutocompleteContext? autocomplete(String text, int caret) => ac.autocompleteAt(EditSource(text), caret);

  /// Inserts `![[path]]` on its own line at [offset] (after a [PendingAction] completes).
  EditResult insertEmbed(String path, int offset, String text) =>
      templates.insertEmbed('![[$path]]', offset, text);

  /// Inserts `![[path]]` for each of [paths] (a paste or a drop of several files): one
  /// paragraph each, blank lines between, as one edit.
  EditResult insertEmbeds(List<String> paths, int offset, String text) =>
      insertParagraphs([for (final p in paths) '![[$p]]'], offset, text);

  /// Inserts [paragraphs] (embeds, links to files that can't be shown) as [insertEmbeds] does.
  EditResult insertParagraphs(List<String> paragraphs, int offset, String text) =>
      templates.insertEmbed(paragraphs.join('\n\n'), offset, text);

  /// A link to the block at the caret ("Copy link to block"), adding a `^id` if needed.
  blocks.BlockLink? blockLink(
    String noteName,
    String text,
    SourceRange selection, {
    String Function()? makeId,
  }) => blocks.blockLink(noteName, EditSource(text), selection, makeId ?? blocks.randomBlockId);

  /// Top-level blocks that get drag handles, as text ranges (frontmatter excluded).
  static List<SourceRange> movableBlocks(String text) {
    final src = EditSource(text);
    return [for (final u in topUnits(src)) u.range(src)];
  }

  static bool looksLikeUrl(String s) => inline.looksLikeUrl(s);
}
