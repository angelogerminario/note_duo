/// Tabs with per-tab back/forward history and each page's view state (internal PLAN §5.2): the model
/// (`Workspace`, immutable), the per-vault store on the device and `workspaceProvider`. Layer 0: no
/// UI here; the shell draws it and features open pages through the notifier.
library;

export 'destination.dart';
export 'editor_view_state.dart';
export 'file_drops.dart';
export 'found_pop.dart';
export 'keep_while_in_a_tab.dart';
export 'library_drag.dart';
export 'name_edit.dart';
export 'page_back.dart';
export 'page_bare.dart';
export 'page_find.dart';
export 'page_menu.dart';
export 'page_note.dart';
export 'page_requests.dart';
export 'phone_history.dart';
export 'two_sides.dart';
export 'workspace_pane.dart';
export 'workspace_provider.dart';
export 'workspace_state.dart';
export 'workspace_store.dart';
export 'workspace_tab.dart';
