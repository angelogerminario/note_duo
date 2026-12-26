/// The library (internal PLAN §5.1): the sidebar's file tree with its file operations, search,
/// pins and tags, and the tag pages. The shell puts its widgets in the sidebar; pages open
/// through the workspace.
library;

export 'add_files.dart' show addFilesGroup;
export 'file_menu.dart';
export 'file_tree.dart';
export 'file_tree_view.dart';
export 'files_header.dart';
export 'library_operations.dart';
export 'library_state.dart';
export 'move_drop_target.dart';
export 'pins.dart';
export 'save_incoming.dart' show showSaveIncoming;
export 'stuck_folders.dart' show StuckBand;
export 'tag_page.dart';
export 'tags_view.dart';
export 'trash.dart';
export 'trash_empty.dart';
export 'trash_page.dart';
