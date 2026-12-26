import '../inline/inline_node.dart';
import '../source_range.dart';
import 'autocomplete.dart';
import 'slash.dart';

/// Inline formatting the toolbar and shortcuts toggle.
enum InlineStyle {
  bold('**', '**', InlineKind.strong),
  italic('*', '*', InlineKind.emphasis),
  strikethrough('~~', '~~', InlineKind.strikethrough),
  highlight('==', '==', InlineKind.highlight),
  code('`', '`', InlineKind.code),
  math(r'$', r'$', InlineKind.math),
  wikilink('[[', ']]', InlineKind.wikiLink);

  const InlineStyle(this.open, this.close, this.kind);

  /// Markers inserted when wrapping.
  final String open, close;

  /// The inline node this style produces.
  final InlineKind kind;
}

enum BlockTypeKind {
  paragraph,
  heading,
  bulletList,
  numberedList,
  taskList,
  quote,
  callout,
  codeBlock,
  mathBlock,
}

/// Targets of "Turn into" and the block-type toolbar buttons.
final class BlockType {
  const BlockType._(this.kind, {this.level = 0, this.name});
  const BlockType.heading(int level) : this._(BlockTypeKind.heading, level: level);

  /// A callout of [type] (`note`, `tip`…).
  const BlockType.callout(String type) : this._(BlockTypeKind.callout, name: type);

  /// A fenced code block; [language] may be empty.
  const BlockType.codeBlock(String language) : this._(BlockTypeKind.codeBlock, name: language);

  static const paragraph = BlockType._(BlockTypeKind.paragraph);
  static const bulletList = BlockType._(BlockTypeKind.bulletList);
  static const numberedList = BlockType._(BlockTypeKind.numberedList);
  static const taskList = BlockType._(BlockTypeKind.taskList);
  static const quote = BlockType._(BlockTypeKind.quote);
  static const mathBlock = BlockType._(BlockTypeKind.mathBlock);

  final BlockTypeKind kind;

  /// Heading level.
  final int level;

  /// Callout type or code language.
  final String? name;

  bool get isList =>
      kind == BlockTypeKind.bulletList ||
      kind == BlockTypeKind.numberedList ||
      kind == BlockTypeKind.taskList;

  @override
  bool operator ==(Object other) =>
      other is BlockType && other.kind == kind && other.level == level && other.name == name;

  @override
  int get hashCode => Object.hash(kind, level, name);

  @override
  String toString() =>
      'BlockType.${kind.name}${level > 0 ? '($level)' : ''}'
      '${name == null ? '' : '($name)'}';
}

/// Editing commands. `EditEngine.apply` returns null when one doesn't apply ("let the text
/// field do its default").
sealed class EditCommand {
  const EditCommand();
}

final class ToggleInline extends EditCommand {
  const ToggleInline(this.style);
  final InlineStyle style;
}

/// `[selection](url)`; a null [url] leaves the caret where the user types it.
final class InsertLink extends EditCommand {
  const InsertLink([this.url]);
  final String? url;
}

/// Return.
final class InsertNewline extends EditCommand {
  const InsertNewline();
}

/// Tab in a list.
final class Indent extends EditCommand {
  const Indent();
}

/// Shift-Tab in a list.
final class Outdent extends EditCommand {
  const Outdent();
}

/// The user typed [text] (one character or a paste): smart pairing and wrapping.
final class Typed extends EditCommand {
  const Typed(this.text);
  final String text;
}

final class Backspace extends EditCommand {
  const Backspace();
}

final class ToggleTask extends EditCommand {
  const ToggleTask();
}

/// `[ ]` → `[/]` → `[x]` → `[-]` → `[ ]`.
final class CycleTaskStatus extends EditCommand {
  const CycleTaskStatus();
}

/// Sets the character between the brackets (adds a box to non-task lines).
final class SetTaskStatus extends EditCommand {
  const SetTaskStatus(this.state);
  final String state;
}

final class TurnInto extends EditCommand {
  const TurnInto(this.type);
  final BlockType type;
}

final class MoveBlockUp extends EditCommand {
  const MoveBlockUp();
}

final class MoveBlockDown extends EditCommand {
  const MoveBlockDown();
}

final class DuplicateBlock extends EditCommand {
  const DuplicateBlock();
}

final class DeleteBlock extends EditCommand {
  const DeleteBlock();
}

final class SelectBlock extends EditCommand {
  const SelectBlock();
}

/// Takes the callout or fence whose block is at the selection away, its text kept: that one
/// alone, whatever quotes are around it (`elements.dart`).
final class UnwrapElement extends EditCommand {
  const UnwrapElement();
}

/// Takes the callout, whole block or line at the selection away with its text: that one alone.
final class RemoveElement extends EditCommand {
  const RemoveElement();
}

/// Makes the callout whose header is at the selection a [type] one (`note`, `tip`…).
final class SetCalloutType extends EditCommand {
  const SetCalloutType(this.type);
  final String type;
}

/// Drag and drop: move top-level block [from] so it lands before the block now at [to]
/// (`to == count` = at the end). Indices into `EditEngine.movableBlocks`.
final class MoveBlock extends EditCommand {
  const MoveBlock(this.from, this.to);
  final int from, to;
}

/// Insert a slash-menu template, removing the typed `/query` at [replacing].
final class InsertTemplate extends EditCommand {
  const InsertTemplate(this.template, this.replacing);
  final SlashTemplate template;
  final SourceRange replacing;
}

/// Apply an autocomplete choice. [keepOpen] leaves the caret inside `[[…]]` (to go on with a
/// `#heading` after choosing a note).
final class ApplySuggestion extends EditCommand {
  const ApplySuggestion(this.context, this.insertText, {this.keepOpen = false});
  final AutocompleteContext context;
  final String insertText;
  final bool keepOpen;
}

final class EditorSettings {
  const EditorSettings({this.indentUnit = '\t', this.autoPair = true});

  /// Inserted by Tab in lists. Obsidian's default is a tab.
  final String indentUnit;

  /// Pair brackets, quotes and backticks while typing.
  final bool autoPair;

  /// Spaces worth one indent level when outdenting space-indented lines.
  int get indentSpaces => indentUnit == '\t' ? 4 : (indentUnit.isEmpty ? 1 : indentUnit.length);
}
