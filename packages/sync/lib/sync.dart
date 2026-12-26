/// Git sync: GitBackend interface, sync loop, merge policy and conflict copies.
///
/// Pure Dart: never imports `package:flutter` or `dart:ui` (internal PLAN §5.3).
library;

export 'src/git/git_backend.dart';
export 'src/git/git_crypt_filter.dart';
export 'src/git/git_dart/git_dart_engine.dart' show GitDartEngine;
export 'src/git/git_dart/http_exchange.dart' show GitHttpClientFactory;
export 'src/git/git_errors.dart';
export 'src/git/git_types.dart';
export 'src/git/isolate_git.dart';
export 'src/merge/conflict_choice.dart';
export 'src/merge/text_changes.dart';
export 'src/merge/text_merge.dart';
export 'src/merge/token_diff.dart' show DiffGranularity, DiffHunk, TokenDiff;
export 'src/policy/content_merger.dart';
export 'src/policy/git_crypt_file_cipher.dart';
export 'src/policy/sync_controller.dart' hide applyLinkFixes;
export 'src/policy/sync_host.dart';
export 'src/policy/sync_messages.dart' show ConflictCopy, ConflictCopyInfo, SyncMessages;
export 'src/policy/sync_settings.dart';
export 'src/policy/sync_state.dart';
export 'src/policy/vault_setup.dart';
