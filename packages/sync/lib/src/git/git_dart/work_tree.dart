// The vault folder as git sees it: the scan, file writes and removals, and `.git/index`.
//
// The index is also our stat cache: a file whose size and mtime (µs) match its entry, and
// that was last modified before the index was written, keeps the entry's blob id. The cache
// is only valid for the filter and attributes it was written with (`.git/noteduo/scan-key.json`):
// another key re-hashes everything, a changed .gitattributes its folder.
//
// Empty folders: git can't store them, so a folder with nothing git would keep gets a virtual
// `.gitkeep` (an empty file) in the scan: committed like a file, never written here; other
// devices check it out as a real hidden file, which keeps the folder.
//
// Files this disk can't hold: a name Windows refuses (`What?.md`, `con.md`), or two names that
// differ only in their capitals on a disk that ignores them (the Mac's, Windows'). They are not
// written; the index marks them skip-worktree (git's own mark for a file left out), and a
// tracked file so marked is kept by the scan, so its absence here never becomes a deletion (it is
// stored again, from its blob, only when encryption was turned on or off).
//
// Left out the same way, on every system: names that lead out of the folder or into a `.git`
// (unsafe_names.dart), and files that would be written through a link.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;
import 'package:vault/vault.dart' show whileSharedSync, windowsRefusesPath;

import 'flat_tree.dart';
import 'git_rules.dart';
import 'unsafe_names.dart';

typedef FileStatKey = ({int mtime, int size});

bool isGitkeep(String path) => path == '.gitkeep' || path.endsWith('/.gitkeep');

final class ScanResult {
  ScanResult(this.tree, this.placeholders, this.stats);

  /// Key (NFC) → entry, as a commit would store the folder.
  final FlatTree tree;

  /// Keys of virtual `.gitkeep` entries.
  final Set<String> placeholders;

  /// Stats of the files scanned (not placeholders), for the index.
  final Map<String, FileStatKey> stats;
}

final class WorkTree {
  WorkTree(this.git, this.rules, {bool Function(String path)? refuses, int? Function()? largest})
      : refuses = refuses ?? (Platform.isWindows ? windowsRefusesPath : _none),
        largest = largest ?? (() => null);
  final Repository git;
  final GitRules rules;

  /// Whether this disk refuses a name in the path (a test on the Mac gives Windows' rule).
  final bool Function(String path) refuses;
  static bool _none(String _) => false;

  /// The bytes the largest file the remote takes may have, null when it doesn't say.
  final int? Function() largest;

  /// Files too big for the remote, as the last [scan] found them.
  List<String> tooBig = const [];

  /// Whether the disk takes `Note.md` and `note.md` for the same file.
  late final bool ignoresCase = Directory(p.join(p.dirname(git.gitDirectory), '.GIT')).existsSync() &&
      p.basename(git.gitDirectory) == '.git';

  String get root => rules.root;
  String abs(String path) => p.join(root, path);
  File get _keyFile => File(p.join(git.gitDirectory, 'noteduo', 'scan-key.json'));

  Map<String, Object?>? _readKey() {
    try {
      return (jsonDecode(_keyFile.readAsStringSync()) as Map).cast<String, Object?>();
    } on Object {
      return null;
    }
  }

  /// Every file git should see. Tracked files are kept even where an ignore rule matches
  /// (git's rule: ignoring applies to new files only); tracked symlinks and submodules are
  /// kept as they are. With [store] (a commit), each new blob is written as soon as its file
  /// is read: what is committed is what was read, and memory stays flat (holding the
  /// contents to write them later kept ~3,000 zlib states alive: 500 MB for 10 MB).
  /// A file [largest] excludes stays as it was committed, or out (it goes in [tooBig]): once in
  /// a commit, it would stop every upload after it.
  ScanResult scan(FlatTree tracked, {bool store = false}) {
    rules.reload();
    final recorded = _readKey();
    final now = rules.cacheKey(const []);
    final globalTrust = recorded != null &&
        recorded['filter'] == now['filter'] &&
        recorded['info'] == now['info'] &&
        recorded['eol'] == now['eol'];
    final recordedAttributes = (recorded?['attributes'] as Map?)?.cast<String, Object?>() ?? const {};
    final index = <String, IndexEntry>{
      for (final e in git.index?.entries ?? const <IndexEntry>[])
        if (e.stage == MergeStage.ordinary && !e.skipWorktree) pathKey(e.path): e,
    };
    final indexFile = File(p.join(git.gitDirectory, 'index'));
    final indexTime =
        globalTrust && indexFile.existsSync() ? indexFile.statSync().modified.microsecondsSinceEpoch : 0;
    final ignore = rules.ignoreRules();
    final marked = leftOut();
    // git-crypt adds 22 bytes.
    final limit = switch (largest()) { null => null, final most => most - (rules.filter == null ? 0 : 22) };
    final big = <String>[];
    final trackedFolders = <String>{
      for (final key in tracked.keys)
        for (var i = key.indexOf('/'); i > 0; i = key.indexOf('/', i + 1)) key.substring(0, i),
    };
    final out = <String, FlatEntry>{};
    final placeholders = <String>{};
    final stats = <String, FileStatKey>{};

    ObjectId hash(String path, Uint8List data) {
      final blob = Blob(rules.toGit(path, data, keep: true));
      return store ? git.objects.write(blob) : blob.id;
    }

    /// Returns whether anything under the folder was kept.
    bool walk(String folder, bool trusted, bool insideIgnored) {
      final folderKey = pathKey(folder);
      final dir = Directory(folder.isEmpty ? root : abs(folder));
      if (folder.isNotEmpty) {
        final gitignore = File(p.join(dir.path, '.gitignore'));
        if (gitignore.existsSync()) ignore.addText(gitignore.readAsStringSync(), base: folderKey);
      }
      if (GitRules.hashText(rules.readAttributes(folder)) != recordedAttributes[folderKey]) trusted = false;
      final List<FileSystemEntity> entries;
      try {
        entries = dir.listSync(followLinks: false)..sort((a, b) => a.path.compareTo(b.path));
      } on FileSystemException {
        return true;
      }
      var keptAny = false;
      for (final entity in entries) {
        final name = p.basename(entity.path);
        if (isDotGit(name)) continue;
        final path = folder.isEmpty ? name : '$folder/$name';
        final key = pathKey(path);
        final known = tracked[key];
        if (entity is Link) {
          if (known != null) {
            out[key] = known;
            keptAny = true;
          }
        } else if (entity is Directory) {
          final ignored = insideIgnored || ignore.isIgnored(key, isDirectory: true);
          if (ignored && !trackedFolders.contains(key)) continue;
          if (walk(path, trusted, ignored)) keptAny = true;
        } else if (entity is File) {
          if (known == null && (insideIgnored || ignore.isIgnored(key))) continue;
          final FileStat stat;
          try {
            stat = entity.statSync();
          } on FileSystemException {
            continue;
          }
          if (limit != null && stat.size > limit) {
            big.add(known?.path ?? key);
            if (known != null) out[key] = known;
            keptAny = true;
            continue;
          }
          final mtime = stat.modified.microsecondsSinceEpoch;
          final cached = index[key];
          final ObjectId id;
          if (trusted &&
              cached != null &&
              _mtime(cached) == mtime &&
              cached.size == stat.size &&
              mtime < indexTime &&
              // A commit needs the blob itself: HEAD has it, anything else is checked.
              (!store || cached.id == known?.id || git.objects.contains(cached.id))) {
            id = cached.id;
          } else {
            final Uint8List data;
            try {
              data = entity.readAsBytesSync();
            } on FileSystemException {
              continue; // deleted while scanning
            }
            id = hash(path, data);
          }
          final mode = known != null && known.isFile ? known.mode : FileMode.regularFile;
          // New files get composed (NFC) names, like desktop git on a Mac.
          out[key] = FlatEntry(known?.path ?? key, mode, id);
          stats[key] = (mtime: mtime, size: stat.size);
          keptAny = true;
        }
      }
      if (keptAny || folder.isEmpty) return keptAny;
      // A tracked submodule or symlink inside counts as content.
      final prefix = '$folderKey/';
      if (tracked.entries.any((e) => e.key.startsWith(prefix) && !e.value.isFile)) return true;
      final path = '$folder/.gitkeep';
      final key = pathKey(path);
      if (insideIgnored || ignore.isIgnored(key)) return false;
      out[key] = FlatEntry(tracked[key]?.path ?? key, FileMode.regularFile, hash(path, Uint8List(0)));
      placeholders.add(key);
      return true;
    }

    walk('', globalTrust, false);
    tracked.forEach((key, entry) {
      if (out.containsKey(key)) return;
      if (!entry.isFile) {
        out[key] = entry;
      } else if (marked.contains(key) || isUnsafePath(entry.path)) {
        // Not here to be read: its blob follows encryption turned on or off.
        final stored = rules.filter == null ? null : git.objects.readTyped<Blob>(entry.id).content;
        final blob = stored == null ? null : Blob(rules.restore(entry.path, stored));
        if (blob == null || blob.id == entry.id) {
          out[key] = entry;
        } else {
          out[key] = FlatEntry(entry.path, entry.mode, store ? git.objects.write(blob) : blob.id);
        }
      }
    });
    rules.followEncryption([for (final entry in out.values) if (entry.isFile) entry.path]);
    tooBig = big;
    return ScanResult(out, placeholders, stats);
  }

  /// The files the index says are not in the folder ([absentIn]); not the virtual `.gitkeep`s.
  Set<String> leftOut() => {
        for (final e in git.index?.entries ?? const <IndexEntry>[])
          if (e.skipWorktree && !isGitkeep(e.path)) pathKey(e.path),
      };

  /// Whether [path] or a folder on its way is a link: writing there would change what it points
  /// to. The scan never follows links either. [folders] remembers the folders asked about.
  bool _throughLink(String path, [Map<String, bool>? folders]) {
    bool folder(String at) =>
        at != '.' &&
        ((folders ?? {})[at] ??= folder(p.posix.dirname(at)) || FileSystemEntity.isLinkSync(abs(at)));
    return folder(p.posix.dirname(path)) || FileSystemEntity.isLinkSync(abs(path));
  }

  /// The keys of [tree]'s files this disk can't hold: unsafe and refused names, those behind a
  /// link, and every name but the first of those that differ only in their capitals.
  Set<String> absentIn(FlatTree tree) {
    final absent = <String>{};
    final seen = <String>{};
    final folders = <String, bool>{};
    final keys = tree.keys.toList();
    if (ignoresCase) keys.sort();
    for (final key in keys) {
      if (!tree[key]!.isFile) continue;
      final path = tree[key]!.path;
      if (isUnsafePath(path) ||
          refuses(path) ||
          (ignoresCase && !seen.add(key.toLowerCase())) ||
          _throughLink(path, folders)) {
        absent.add(key);
      }
    }
    return absent;
  }

  static int _mtime(IndexEntry e) => e.mtimeSeconds * 1000000 + e.mtimeNanoseconds ~/ 1000;

  /// The blob id the file at [path] would have now, or null when it's missing.
  ObjectId? currentId(String path) {
    final file = File(abs(path));
    if (!file.existsSync()) return null;
    return Blob(rules.toGit(path, file.readAsBytesSync())).id;
  }

  Uint8List read(String path) => File(abs(path)).readAsBytesSync();

  /// Writes [data] atomically; returns its stat for the index. An empty `.gitkeep` only
  /// makes its folder.
  /// Callers leave out what [absentIn] names; a path that is unsafe all the same is refused here.
  FileStatKey? write(String path, Uint8List data) {
    if (isUnsafePath(path) || _throughLink(path)) throw FileSystemException('Not a path inside the vault', path);
    if (isGitkeep(path) && data.isEmpty) {
      Directory(p.dirname(abs(path))).createSync(recursive: true);
      return null;
    }
    final file = File(abs(path));
    file.parent.createSync(recursive: true);
    final temp = Directory(p.join(git.gitDirectory, 'noteduo', 'tmp'))..createSync(recursive: true);
    final staged = File(p.join(temp.path, '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}'))
      ..writeAsBytesSync(data, flush: true);
    whileSharedSync(() => staged.renameSync(file.path));
    if (p.basename(path) == '.gitattributes') rules.reload();
    final stat = file.statSync();
    return (mtime: stat.modified.microsecondsSinceEpoch, size: stat.size);
  }

  /// Deletes [path] and the folders it leaves empty (a folder holding only `.DS_Store`
  /// counts as empty; never the vault itself).
  void remove(String path) {
    if (isUnsafePath(path) || _throughLink(path)) return;
    final file = File(abs(path));
    if (file.existsSync()) whileSharedSync(file.deleteSync);
    var dir = file.parent;
    while (p.isWithin(root, dir.path) && dir.existsSync()) {
      final names = dir.listSync().map((e) => p.basename(e.path));
      if (!names.every((n) => n == '.DS_Store')) break;
      whileSharedSync(() => dir.deleteSync(recursive: true));
      dir = dir.parent;
    }
  }

  /// Rewrites `.git/index` to match [tree], so desktop git sees the folder as clean. [known]
  /// holds the stat of files whose content is known to equal their blob; the rest get an
  /// empty stat (re-hashed on the next scan, by us and by desktop git).
  void writeIndex(FlatTree tree, Map<String, FileStatKey> known) {
    final entries = <IndexEntry>[];
    final absent = absentIn(tree), before = leftOut();
    for (final MapEntry(:key, value: e) in tree.entries) {
      final stat = known[key];
      final seconds = (stat?.mtime ?? 0) ~/ 1000000, nanos = (stat?.mtime ?? 0) % 1000000 * 1000;
      entries.add(IndexEntry(
        path: e.path,
        id: e.id,
        mode: e.mode.numeric,
        ctimeSeconds: seconds,
        ctimeNanoseconds: nanos,
        mtimeSeconds: seconds,
        mtimeNanoseconds: nanos,
        size: stat?.size ?? 0,
        skipWorktree: absent.contains(key) ||
            ((isGitkeep(e.path) || before.contains(key)) && !File(abs(e.path)).existsSync()),
      ));
    }
    GitIndex(entries: entries).writeTo(p.join(git.gitDirectory, 'index'));
    final folders = {
      for (final e in tree.values)
        if (p.posix.basename(e.path) == '.gitattributes') pathKey(p.posix.dirname(e.path) == '.' ? '' : p.posix.dirname(e.path)),
    };
    _keyFile
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(rules.cacheKey(folders)));
  }

  /// Stats from the current index for entries whose blob is unchanged in [tree].
  Map<String, FileStatKey> indexStats(FlatTree tree) => {
        for (final e in git.index?.entries ?? const <IndexEntry>[])
          if (tree[pathKey(e.path)]?.id == e.id && e.size > 0) pathKey(e.path): (mtime: _mtime(e), size: e.size),
      };
}
