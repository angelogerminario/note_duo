/// Vault index: links, backlinks, unlinked mentions, tags, tasks, full-text search and
/// rename plans, in SQLite with FTS5.
///
/// Pure Dart: never imports `package:flutter` or `dart:ui` (internal PLAN §5.3).
library;

export 'src/fuzzy.dart' show FuzzyMatcher;
export 'src/index_queries.dart';
export 'src/index_runner.dart';
export 'src/index_types.dart';
export 'src/mention_link.dart';
export 'src/note_index.dart';
export 'src/note_service.dart';
export 'src/sql.dart' show IndexSchemaTooNew;
export 'src/vault_indexer.dart';
