/// The note editor (internal EDITOR): a note's open document (`noteDocumentProvider`, one per
/// note, shared by the tabs showing it; it saves its edits) and the view that edits it
/// (`NoteView`). Layer 1.
library;

export 'caret_speed.dart';
export 'deleted_notice.dart';
export 'document/note_document.dart' show NoteDocument, TextBuffer;
export 'document/note_document_provider.dart';
export 'editor_scope.dart';
export 'model/editor_doc.dart' show DocChange;
export 'model/keyboard_rules.dart' show DocEdit;
export 'model/text_sel.dart' show TextSel;
export 'note_links.dart' show WorkspaceLinks;
export 'note_look.dart';
export 'note_top.dart';
export 'note_view.dart';
export 'view/editor_bar.dart' show EditorBar;
export 'view/editor_names.dart' show EditorName;
export 'view/embed_bodies.dart';
export 'view/embed_view.dart' show EmbedCache;
export 'view/link_host.dart' show FileEmbed, FileEmbedKind;
export 'view/note_blocks_view.dart' show NoteBlocksView;
export 'view/note_editor.dart' show NoteEditor, NoteEditorState;
export 'view/note_preview.dart';
export 'view/toolbar_layer.dart' show toolbarCover, toolbarEdges;
export 'view/toolbar_menus.dart' show calloutName, insertGroups, insertsOf;
