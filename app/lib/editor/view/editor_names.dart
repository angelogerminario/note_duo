import 'package:flutter/widgets.dart' show IconData, SingleActivator;
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'editor_actions.dart';

/// Everything the editor makes or does to the text at the caret: one name and one icon each, the
/// same in the toolbar, the Insert panel, the `/` menu, the right click's menu and the menu bar.
/// ([SlashItem.title] is the name of the ones `/` offers.)
enum EditorName {
  text('Text', FLucideIcons.pilcrow),
  heading1('Heading 1', FLucideIcons.heading1),
  heading2('Heading 2', FLucideIcons.heading2),
  heading3('Heading 3', FLucideIcons.heading3),
  heading4('Heading 4', FLucideIcons.heading4),
  heading5('Heading 5', FLucideIcons.heading5),
  heading6('Heading 6', FLucideIcons.heading6),

  bullets('Bullets', FLucideIcons.list),
  numbers('Numbers', FLucideIcons.listOrdered),
  task('Task', FLucideIcons.squareCheck),
  quote('Quote', FLucideIcons.textQuote),
  outdent('Outdent', FLucideIcons.indentDecrease),
  indent('Indent', FLucideIcons.indentIncrease),

  bold('Bold', FLucideIcons.bold),
  italic('Italic', FLucideIcons.italic),
  strike('Strike', FLucideIcons.strikethrough),
  highlight('Highlight', FLucideIcons.highlighter),
  code('Code', FLucideIcons.code),
  link('Link', AppIcons.link),

  photo('Picture', AppIcons.picture),
  camera('Camera', FLucideIcons.camera),
  table('Table', FLucideIcons.table),
  date('Date', AppIcons.calendar),
  noteLink('Note Link', FLucideIcons.brackets),
  tag('Tag', AppIcons.tag),
  callout('Callout', FLucideIcons.messageSquareWarning),

  codeBlock('Code Block', FLucideIcons.codeXml),
  formula('Formula', FLucideIcons.squareSigma),
  inlineMath('Inline Math', FLucideIcons.sigma),
  diagram('Diagram', FLucideIcons.workflow),
  divider('Divider', FLucideIcons.minus),
  newCanvas('New Canvas', AppIcons.canvas),
  pickCanvas('Pick Canvas', FLucideIcons.squareDashedMousePointer),
  embedNote('Embed Note', FLucideIcons.fileInput),

  undo('Undo', AppIcons.undo),
  redo('Redo', AppIcons.redo);

  const EditorName(this.label, this.icon);

  final String label;
  final IconData icon;

  static const headings = [text, heading1, heading2, heading3, heading4, heading5, heading6];
  static const lists = [bullets, numbers, task, quote, outdent, indent];
  static const styles = [bold, italic, strike, highlight, code, link];

  /// The lines' kinds a block can be turned into.
  static const kinds = [...headings, bullets, numbers, task, quote];

  /// The kind of line it makes; null when it makes none.
  BlockType? get block => switch (this) {
    text => BlockType.paragraph,
    heading1 => const BlockType.heading(1),
    heading2 => const BlockType.heading(2),
    heading3 => const BlockType.heading(3),
    heading4 => const BlockType.heading(4),
    heading5 => const BlockType.heading(5),
    heading6 => const BlockType.heading(6),
    bullets => BlockType.bulletList,
    numbers => BlockType.numberedList,
    task => BlockType.taskList,
    quote => BlockType.quote,
    _ => null,
  };

  /// The style it puts on the words; null when it is none.
  InlineStyle? get style => switch (this) {
    bold => InlineStyle.bold,
    italic => InlineStyle.italic,
    strike => InlineStyle.strikethrough,
    highlight => InlineStyle.highlight,
    code => InlineStyle.code,
    noteLink => InlineStyle.wikilink,
    inlineMath => InlineStyle.math,
    _ => null,
  };

  /// What it runs on the selection; null for what asks for more (a photo, a template of `/`).
  EditCommand? get command => switch (this) {
    task => const ToggleTask(),
    outdent => const Outdent(),
    indent => const Indent(),
    link => const InsertLink(),
    _ => switch ((style, block)) {
      (final style?, _) => ToggleInline(style),
      (_, final block?) => TurnInto(block),
      _ => null,
    },
  };

  /// The name of what `/` puts in with [template].
  static EditorName of(SlashTemplate template) => switch (template.kind) {
    SlashKind.heading => headings[template.level],
    SlashKind.bulletList => bullets,
    SlashKind.numberedList => numbers,
    SlashKind.taskList => task,
    SlashKind.quote => quote,
    SlashKind.callout => callout,
    SlashKind.divider => divider,
    SlashKind.codeBlock => codeBlock,
    SlashKind.mathBlock => formula,
    SlashKind.mermaid => diagram,
    SlashKind.table => table,
    SlashKind.drawing || SlashKind.newCanvas => newCanvas,
    SlashKind.image => photo,
    SlashKind.camera => camera,
    SlashKind.embedCanvas => pickCanvas,
    SlashKind.noteLink => noteLink,
    SlashKind.embed => embedNote,
    SlashKind.date => date,
  };

  /// The keys that do the same, on this system; null without any.
  SingleActivator? get keys {
    final command = this.command;
    if (command == null) return null;
    bool runs(EditCommand other) => switch ((command, other)) {
      (ToggleInline(:final style), ToggleInline(style: final its)) => style == its,
      (TurnInto(:final type), TurnInto(type: final its)) => type == its,
      _ => identical(command, other),
    };
    for (final MapEntry(:key, :value) in editorKeys.entries) {
      if (key is SingleActivator && value is EngineCommandIntent && runs(value.command)) return key;
    }
    return null;
  }
}
