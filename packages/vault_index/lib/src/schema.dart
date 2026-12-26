import 'sql.dart';

// The index schema. Add a SchemaMigration for every change; never edit a shipped one.
//
// - Paths are stored in NFC (`VaultPath.key`), whatever the disk's spelling.
// - `*_lower` keys are NFC then `toLowerCase()` in Dart: Unicode-correct, unlike SQLite's
//   ASCII-only `lower()`.
// - Ranges are UTF-16 offsets, `[start, end)`; dates are microseconds since the epoch.
// - Lists packed into one column are joined with U+001F.

const schemaMigrations = [
  SchemaMigration(1, '''
CREATE TABLE notes (
    id              INTEGER PRIMARY KEY,
    path            TEXT NOT NULL UNIQUE,
    path_lower      TEXT NOT NULL,      -- full path with extension
    folder_lower    TEXT NOT NULL,      -- parent folder, '' = vault root
    name_lower      TEXT NOT NULL,      -- file name with extension
    stem_lower      TEXT NOT NULL,      -- file name without extension
    title           TEXT NOT NULL,
    title_explicit  INTEGER NOT NULL,   -- 1 = from an H1, 0 = file stem fallback
    modified        INTEGER NOT NULL,   -- microseconds since the epoch
    excerpt         TEXT NOT NULL,
    word_count      INTEGER NOT NULL
);
CREATE INDEX notes_stem ON notes(stem_lower);
CREATE INDEX notes_modified ON notes(modified DESC);

CREATE TABLE aliases (
    path        TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE ON UPDATE CASCADE,
    ord         INTEGER NOT NULL,
    alias       TEXT NOT NULL,
    alias_lower TEXT NOT NULL
);
CREATE INDEX aliases_lower ON aliases(alias_lower);
CREATE INDEX aliases_path ON aliases(path);

CREATE TABLE tags (
    path      TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE ON UPDATE CASCADE,
    ord       INTEGER NOT NULL,
    tag       TEXT NOT NULL,
    tag_lower TEXT NOT NULL
);
CREATE INDEX tags_lower ON tags(tag_lower);
CREATE INDEX tags_path ON tags(path);

CREATE TABLE properties (
    path      TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE ON UPDATE CASCADE,
    ord       INTEGER NOT NULL,
    key       TEXT NOT NULL,
    key_lower TEXT NOT NULL,
    type      TEXT NOT NULL,            -- text | list | number | checkbox | date | datetime | null
    value     TEXT
);
CREATE INDEX properties_path ON properties(path);
CREATE INDEX properties_key ON properties(key_lower);

CREATE TABLE links (
    id          INTEGER PRIMARY KEY,
    source      TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE ON UPDATE CASCADE,
    ord         INTEGER NOT NULL,
    kind        INTEGER NOT NULL,       -- 0 wikiLink, 1 embed, 2 markdown
    target      TEXT NOT NULL,          -- as parsed (Markdown links decoded, .md dropped)
    target_key  TEXT NOT NULL,          -- last component, lowercased, '.md' stripped
    heading     TEXT,
    block_id    TEXT,
    alias       TEXT,
    range_start INTEGER NOT NULL,
    range_end   INTEGER NOT NULL,
    target_start INTEGER NOT NULL,
    target_end  INTEGER NOT NULL,
    raw_target  TEXT,                   -- source text at the target range, when known
    context     TEXT NOT NULL           -- the line containing the link
);
CREATE INDEX links_key ON links(target_key);
CREATE INDEX links_source ON links(source);

CREATE TABLE headings (
    path        TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE ON UPDATE CASCADE,
    ord         INTEGER NOT NULL,
    level       INTEGER NOT NULL,
    text        TEXT NOT NULL,
    range_start INTEGER NOT NULL,
    range_end   INTEGER NOT NULL
);
CREATE INDEX headings_path ON headings(path);

CREATE TABLE block_ids (
    path     TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE ON UPDATE CASCADE,
    block_id TEXT NOT NULL
);
CREATE INDEX block_ids_path ON block_ids(path);

CREATE TABLE tasks (
    id             INTEGER PRIMARY KEY,
    path           TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE ON UPDATE CASCADE,
    ord            INTEGER NOT NULL,
    line           INTEGER NOT NULL,
    state          TEXT NOT NULL,       -- the checkbox character
    is_open        INTEGER NOT NULL,
    text           TEXT NOT NULL,
    text_lower     TEXT NOT NULL,
    checkbox_start INTEGER NOT NULL,
    checkbox_end   INTEGER NOT NULL,
    range_start    INTEGER NOT NULL,
    range_end      INTEGER NOT NULL,
    due            TEXT,                -- YYYY-MM-DD (sorts as text)
    scheduled      TEXT,
    start          TEXT,
    completed      TEXT,
    priority       INTEGER NOT NULL,    -- TaskPriority.index: higher = more urgent
    tags           TEXT NOT NULL,
    heading_path   TEXT NOT NULL,
    depth          INTEGER NOT NULL
);
CREATE INDEX tasks_open_due ON tasks(is_open, due);
CREATE INDEX tasks_path ON tasks(path);

CREATE TABLE task_tags (
    task_id   INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    tag_lower TEXT NOT NULL
);
CREATE INDEX task_tags_task ON task_tags(task_id);
CREATE INDEX task_tags_lower ON task_tags(tag_lower);

CREATE TABLE files (
    path         TEXT PRIMARY KEY,
    path_lower   TEXT NOT NULL,
    folder_lower TEXT NOT NULL,
    name_lower   TEXT NOT NULL,
    stem_lower   TEXT NOT NULL,
    kind         TEXT NOT NULL,         -- VaultItemKind.name
    modified     INTEGER NOT NULL
);
CREATE INDEX files_name ON files(name_lower);

-- rowid = notes.id
CREATE VIRTUAL TABLE notes_fts USING fts5(
    title, body, tags,
    tokenize = 'unicode61 remove_diacritics 2'
);
'''),
  // Canvases' words (cards, group labels, handwriting's text): their canvases are read again on
  // the next scan.
  SchemaMigration(2, '''
CREATE VIRTUAL TABLE files_fts USING fts5(
    path UNINDEXED, title, body,
    tokenize = 'unicode61 remove_diacritics 2'
);
DELETE FROM files WHERE kind = 'canvas';
'''),
  // Which canvases are paper (they have pages), for their icon: read again on the next scan.
  SchemaMigration(3, '''
ALTER TABLE files ADD COLUMN paper INTEGER NOT NULL DEFAULT 0;
DELETE FROM files WHERE kind = 'canvas';
DELETE FROM files_fts;
'''),
];
