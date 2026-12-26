import 'dart:io';
import 'dart:typed_data';

import 'package:obsidian_md/obsidian_md.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/src/schema.dart';
import 'package:vault_index/src/sql.dart';
import 'package:vault_index/vault_index.dart';

// The SQLite wrapper and the schema.

void main() {
  late Sql db;
  setUp(() => db = Sql.open());
  tearDown(() => db.close());

  test('values round-trip, Unicode and NUL included', () {
    db.execute('CREATE TABLE t (a TEXT, b INTEGER, c REAL, d BLOB, e TEXT)');
    const text = 'héllo 👋🏽 \x00 tail';
    db.run('INSERT INTO t VALUES (?, ?, ?, ?, ?)', [text, 42, 1.5, Uint8List.fromList([1, 2, 3]), null]);
    final row = db.first('SELECT a, b, c, d, e FROM t')!;
    expect(row.text(0), text);
    expect(row.integer(1), 42);
    expect(row.real(2), 1.5);
    expect(row.columnAt(3), [1, 2, 3]);
    expect(row.optionalText(4), isNull);
  });

  test('a transaction rolls back on error', () {
    db.execute('CREATE TABLE t (a INTEGER)');
    expect(
        () => db.transaction(() {
              db.run('INSERT INTO t VALUES (1)');
              throw const FormatException('boom');
            }),
        throwsFormatException);
    expect(db.first('SELECT count(*) FROM t')!.integer(0), 0);
  });

  test('nested transactions use savepoints', () {
    db.execute('CREATE TABLE t (a INTEGER)');
    db.transaction(() {
      db.run('INSERT INTO t VALUES (1)');
      try {
        db.transaction(() {
          db.run('INSERT INTO t VALUES (2)');
          throw const FormatException('boom');
        });
      } on FormatException {
        // The inner part is gone, the outer part stays.
      }
    });
    expect([for (final r in db.query('SELECT a FROM t')) r.integer(0)], [1]);
  });

  test('an argument count mismatch throws', () {
    db.execute('CREATE TABLE t (a INTEGER)');
    expect(() => db.run('INSERT INTO t VALUES (?)'), throwsArgumentError);
  });

  test('migrations set user_version and reject a newer schema', () {
    const v1 = SchemaMigration(1, 'CREATE TABLE a (x)'), v2 = SchemaMigration(2, 'CREATE TABLE b (y)');
    db.migrate([v2, v1]);
    expect(db.userVersion, 2);
    db.migrate([v1, v2]); // a no-op
    expect(() => db.migrate([v1]), throwsA(const IndexSchemaTooNew(2, 1)));
  });

  test('the schema applies and FTS5 folds diacritics', () {
    db.migrate(schemaMigrations);
    expect(db.userVersion, schemaMigrations.last.version);
    db.run("INSERT INTO notes_fts (rowid, title, body, tags) VALUES (1, 'Café', 'naïve résumé', '')");
    final hits = db.query('SELECT rowid FROM notes_fts WHERE notes_fts MATCH ?', ['cafe resume']);
    expect([for (final r in hits) r.integer(0)], [1]);
  });

  test('a file database uses WAL and persists', () {
    final dir = Directory.systemTemp.createTempSync('vault_index_sql_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = '${dir.path}/index.sqlite';
    NoteIndex.open(file)
      ..upsert(VaultPath('A.md'), DateTime(2026, 11, 23), const NoteMetadata(title: 'Alpha'))
      ..close();
    final raw = sqlite3.open(file);
    expect(raw.select('PRAGMA journal_mode').first.columnAt(0), 'wal');
    raw.close();
    final reopened = NoteIndex.open(file);
    expect(reopened.note(VaultPath('A.md'))?.title, 'Alpha');
    reopened.close();
  });
}
