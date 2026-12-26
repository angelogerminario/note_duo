/// Obsidian-flavoured Markdown: block splitter, inline parser with UTF-16 source ranges,
/// metadata and edit operations.
///
/// Pure Dart: never imports `package:flutter` or `dart:ui` (internal PLAN §5.3).
library;

export 'src/blocks/source_block.dart';
export 'src/blocks/split.dart';
export 'src/blocks/table.dart';
export 'src/edit/autocomplete.dart' show AutocompleteContext, AutocompleteKind;
export 'src/edit/block_commands.dart' show BlockLink, randomBlockId;
export 'src/edit/edit_command.dart';
export 'src/edit/edit_engine.dart';
export 'src/edit/edit_result.dart';
export 'src/edit/formats.dart' show ActiveFormats;
export 'src/edit/line_prefix.dart' show LinePrefix, ListMarker, renumberOrderedLists;
export 'src/edit/slash.dart';
export 'src/edit/table_chart.dart';
export 'src/edit/table_edits.dart';
export 'src/edit/table_text.dart';
export 'src/inline/footnotes.dart';
export 'src/inline/inline_node.dart';
export 'src/inline/inline_parser.dart' show autolinkHref, parseInline, safeInlineHtmlTags;
export 'src/inline/link_refs.dart';
export 'src/inline/unescape.dart';
export 'src/metadata/block_section.dart';
export 'src/metadata/extract.dart';
export 'src/metadata/flashcard_sections.dart';
export 'src/metadata/flashcards.dart';
export 'src/metadata/frontmatter.dart';
export 'src/metadata/heading_section.dart';
export 'src/metadata/kanban.dart';
export 'src/metadata/kanban_edit.dart';
export 'src/metadata/note_metadata.dart';
export 'src/metadata/task_fields.dart';
export 'src/source_range.dart';
