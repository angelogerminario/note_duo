import 'dart:io' show sleep;

import 'package:sqlite3/sqlite3.dart';

/// The index was written by a newer app version. The index is a cache: delete the file and
/// rebuild (`NoteIndex.openOrReset` does).
final class IndexSchemaTooNew implements Exception {
  const IndexSchemaTooNew(this.found, this.supported);
  final int found, supported;

  @override
  bool operator ==(Object other) =>
      other is IndexSchemaTooNew && other.found == found && other.supported == supported;

  @override
  int get hashCode => Object.hash(found, supported);

  @override
  String toString() => 'IndexSchemaTooNew(found $found, supported $supported)';
}

/// One schema step; versions live in `PRAGMA user_version`.
final class SchemaMigration {
  const SchemaMigration(this.version, this.sql);
  final int version;
  final String sql;
}

/// A small wrapper over one SQLite connection: cached prepared statements, nested
/// transactions (savepoints), migrations. Synchronous: it lives in one isolate (the index
/// worker), which serialises every call.
final class Sql {
  Sql._(this._db);

  /// [path] null → a private in-memory database.
  factory Sql.open([String? path]) {
    final db = path == null ? sqlite3.openInMemory() : sqlite3.open(path);
    try {
      db.execute('PRAGMA busy_timeout = 2000');
      if (path != null) {
        _useWal(db);
        db.execute('PRAGMA synchronous = NORMAL');
      }
      db.execute('PRAGMA foreign_keys = ON');
    } catch (_) {
      db.close();
      rethrow;
    }
    return Sql._(db);
  }

  /// Another connection to the file may just be closing (a vault opened again at once). SQLite then
  /// says "locked" here without waiting its `busy_timeout`, so it is asked again for as long.
  static void _useWal(Database db) {
    final waited = Stopwatch()..start();
    while (true) {
      try {
        return db.execute('PRAGMA journal_mode = WAL');
      } on SqliteException catch (e) {
        const busy = 5;
        if (e.resultCode != busy || waited.elapsedMilliseconds > 2000) rethrow;
        sleep(const Duration(milliseconds: 20));
      }
    }
  }

  final Database _db;
  final _statements = <String, PreparedStatement>{};
  int _depth = 0;

  /// One or more statements without parameters (DDL, pragmas).
  void execute(String sql) => _db.execute(sql);

  /// One statement with parameters, rows discarded.
  void run(String sql, [List<Object?> args = const []]) => _statement(sql).execute(args);

  List<Row> query(String sql, [List<Object?> args = const []]) => _statement(sql).select(args);

  Row? first(String sql, [List<Object?> args = const []]) {
    final rows = query(sql, args);
    return rows.isEmpty ? null : rows.first;
  }

  int get lastInsertRowId => _db.lastInsertRowId;

  int get userVersion => _db.userVersion;
  set userVersion(int version) => _db.userVersion = version;

  /// Runs [body] in a transaction; nested calls use savepoints. Rolls back on error.
  T transaction<T>(T Function() body) {
    final depth = _depth;
    final savepoint = 'sp$depth';
    _db.execute(depth == 0 ? 'BEGIN IMMEDIATE' : 'SAVEPOINT $savepoint');
    _depth++;
    try {
      final result = body();
      _db.execute(depth == 0 ? 'COMMIT' : 'RELEASE $savepoint');
      return result;
    } catch (_) {
      if (depth == 0) {
        _db.execute('ROLLBACK');
      } else {
        _db.execute('ROLLBACK TO $savepoint');
        _db.execute('RELEASE $savepoint');
      }
      rethrow;
    } finally {
      _depth--;
    }
  }

  /// Applies every migration newer than the database, each in its own transaction.
  void migrate(List<SchemaMigration> migrations) {
    final ordered = [...migrations]..sort((a, b) => a.version - b.version);
    final latest = ordered.isEmpty ? 0 : ordered.last.version;
    final current = userVersion;
    if (current > latest) throw IndexSchemaTooNew(current, latest);
    for (final m in ordered.where((m) => m.version > current)) {
      transaction(() {
        if (userVersion >= m.version) return; // another connection was first
        execute(m.sql);
        userVersion = m.version;
      });
    }
  }

  void close() {
    for (final s in _statements.values) {
      s.close();
    }
    _statements.clear();
    _db.close();
  }

  PreparedStatement _statement(String sql) =>
      _statements[sql] ??= _db.prepare(sql, persistent: true);
}

/// Typed column reads by position.
extension RowColumns on Row {
  String text(int i) => columnAt(i) as String? ?? '';
  String? optionalText(int i) => columnAt(i) as String?;
  int integer(int i) => columnAt(i) as int? ?? 0;
  double real(int i) => (columnAt(i) as num?)?.toDouble() ?? 0;
  bool flag(int i) => integer(i) != 0;
}
