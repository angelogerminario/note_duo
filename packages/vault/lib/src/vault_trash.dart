part of 'vault.dart';

// The vault's trash (FILE_FORMATS.md, "Trash"): deleting moves to `.trash/`, a record there says
// where each item was, and restoring moves it back.

/// Something in the vault's trash.
final class TrashedItem {
  const TrashedItem({
    required this.path,
    required this.kind,
    this.from,
    this.deleted,
    this.notes = 0,
    this.files = 0,
  });

  /// Where it is now: `.trash/<name>`.
  final VaultPath path;
  final VaultItemKind kind;

  /// Where it was, when the vault remembers (null: another app deleted it, or the record is gone).
  final VaultPath? from;

  /// When it was deleted, when the vault remembers.
  final DateTime? deleted;

  /// How many notes, and files of any kind, are in it (a folder's).
  final int notes, files;

  bool get isFolder => kind == VaultItemKind.folder;

  /// Its name as it was (in the trash it may have a number at its end).
  String get name => from?.name ?? path.name;

  @override
  String toString() => 'TrashedItem($path, from: $from)';
}

/// What a restore did: the item is at `path` now; it was at `from` (null: not known, so it went to
/// the vault's root).
typedef RestoredItem = ({VaultPath path, VaultPath? from});

/// The record's file in the trash.
const _trashRecordName = '.noteduo-trash.json';

/// Two dates of one file: a disk may keep them to two seconds (exFAT).
bool _sameTime(DateTime a, DateTime b) => a.difference(b).abs() <= const Duration(seconds: 2);

extension VaultTrash on Vault {
  static final _recordPath = VaultPath('.trash/$_trashRecordName');

  /// Moves to `.trash/` (a unique name there on conflict) and remembers where it was. Where it is
  /// in the trash now.
  Future<VaultPath> trash(VaultPath path) => _serial(() async {
    if (path.isRoot) throw const VaultInvalidName('');
    final s = await fs.stat(path.value);
    if (s == null) throw VaultNotFound(path);
    final descendants = await _descendants(path);
    final destination = await _unique(Vault.trashFolder.child(path.name)!);
    // Before the move: were the app to stop between the two, the place is known. A trash whose
    // record can't be written still takes the item.
    if (!path.isHidden) {
      try {
        await _remember(destination, path, s);
      } on VaultException {
        // put back at the root, then
      }
    }
    await _rawMove(path, destination, caseOnly: false);
    // Children first, deepest first; then the item.
    descendants.sort((a, b) => b.key.compareTo(a.key));
    for (final child in descendants) {
      await _recordOwn(VaultDeleted(child));
    }
    await _recordOwn(VaultDeleted(path), removed: path);
    return destination;
  });

  /// What is in the trash, the latest deleted first; what the vault has no date for last, by name.
  Future<List<TrashedItem>> trashed() => _serial(() async {
    final entries = await _trashEntries();
    if (entries.isEmpty) return const <TrashedItem>[];
    final record = await _trashRecord() ?? const <String, Object?>{};
    final items = <TrashedItem>[];
    for (final entry in entries) {
      final path = Vault.trashFolder.child(entry.name);
      if (path == null) continue;
      final place = _placeOf(record[path.name], entry.stat);
      var notes = 0, files = 0;
      if (entry.stat.isFolder) {
        try {
          for (final e in (await scanVisible(fs, path)).entries) {
            if (e.value.isFolder) continue;
            files++;
            if (e.key.kind == VaultItemKind.note) notes++;
          }
        } on FsException {
          continue; // gone meanwhile
        }
      }
      items.add(
        TrashedItem(
          path: path,
          kind: entry.stat.isFolder ? VaultItemKind.folder : path.kind,
          from: place?.from,
          deleted: place?.deleted,
          notes: notes,
          files: files,
        ),
      );
    }
    return items..sort(
      (a, b) => switch ((a.deleted, b.deleted)) {
        (final x?, final y?) when x != y => y.compareTo(x),
        (null, _?) => 1,
        (_?, null) => -1,
        _ => a.path.compareTo(b.path),
      },
    );
  });

  /// Puts [item] (`.trash/<name>`) back where it was, its folders made again when they are gone;
  /// at the vault's root when its place isn't known (or a file has taken a folder's name). Never
  /// over anything: a name taken since gets a number.
  Future<RestoredItem> restore(VaultPath item) => _serial(() async {
    if (item.parent != Vault.trashFolder || item.name.startsWith('.')) throw VaultNotFound(item);
    final s = await fs.stat(item.value);
    if (s == null) throw VaultNotFound(item);
    final from = _placeOf((await _trashRecord())?[item.name], s)?.from;
    final target = from != null && await _canHold(from.parent!) ? from : VaultPath(from?.name ?? item.name);
    final to = await _unique(target);
    final inside = await _descendants(item);
    final newFolders = await _missingAncestors(to);
    await _rawMove(item, to, caseOnly: false);
    for (final folder in newFolders) {
      await _recordOwn(VaultCreated(folder), added: [folder]);
    }
    await _recordOwn(VaultCreated(to), added: [to]);
    for (final child in inside) {
      final at = to.child(child.value.substring(item.value.length + 1));
      if (at != null) await _recordOwn(VaultCreated(at));
    }
    try {
      await _forget(item.name);
    } on VaultException {
      // A place left in the record for a name no longer there is passed over.
    }
    return (path: to, from: target == from ? from : null);
  });

  /// Deletes [items] (`.trash/<name>`, as [trashed] listed them) for good; whatever else is in the
  /// trash by now stays. One already gone is passed over.
  Future<void> emptyTrash(Iterable<VaultPath> items) => _serial(() async {
    final going = items.toList();
    for (final item in going) {
      if (item.parent != Vault.trashFolder || item.name.startsWith('.')) throw VaultNotFound(item);
    }
    for (final item in going) {
      await Vault._guard(item, () => fs.delete(item.value));
    }
    try {
      final record = await _trashRecord();
      if (record != null && record.isNotEmpty) await _writeRecord(record);
    } on VaultException {
      // Places left for names no longer there are passed over.
    }
  });

  /// Whether [folder] is a folder, or can be made one: nothing on the way to it is a file.
  Future<bool> _canHold(VaultPath folder) async {
    for (VaultPath? at = folder; at != null && !at.isRoot; at = at.parent) {
      final s = await fs.stat(at.value);
      if (s != null) return s.isFolder;
    }
    return true;
  }

  Future<List<FsEntry>> _trashEntries() async {
    if ((await fs.stat(Vault.trashFolder.value))?.isFolder != true) return const [];
    final entries = await Vault._guard(Vault.trashFolder, () => fs.list(Vault.trashFolder.value));
    return [
      for (final e in entries)
        if (!e.name.startsWith('.')) e,
    ];
  }

  /// The record's items by their name in the trash; null when it can't be read (a cipher's key
  /// missing), empty when it isn't there or isn't JSON.
  Future<Map<String, Object?>?> _trashRecord() async {
    if (!await _exists(_recordPath)) return {};
    final String text;
    try {
      text = decodeText(await _read(_recordPath));
    } on VaultException {
      return null;
    }
    try {
      final json = jsonDecode(text);
      if (json case {'items': final Map<String, Object?> items}) return items;
    } on FormatException {
      // started anew
    }
    return {};
  }

  /// Where and when [entry] says the thing now at [now] was deleted. A file with another date than
  /// the one deleted isn't that one (another app put its own there under the same name).
  static ({VaultPath from, DateTime? deleted})? _placeOf(Object? entry, FsStat now) {
    if (entry is! Map<String, Object?>) return null;
    DateTime? date(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;
    final from = switch (entry['from']) {
      final String s => VaultPath.tryParse(s),
      _ => null,
    };
    if (from == null || from.isRoot || from.isHidden) return null;
    final modified = date(entry['modified']);
    if (modified == null ? !now.isFolder : now.isFolder || !_sameTime(modified, now.modified)) return null;
    return (from: from, deleted: date(entry['deleted']));
  }

  Future<void> _remember(VaultPath inTrash, VaultPath from, FsStat s) async {
    final record = await _trashRecord();
    if (record == null) return;
    await _writeRecord({
      ...record,
      inTrash.name: {
        'from': from.value,
        'deleted': DateTime.now().toUtc().toIso8601String(),
        if (!s.isFolder) 'modified': s.modified.toUtc().toIso8601String(),
      },
    }, keep: inTrash.name);
  }

  Future<void> _forget(String name) async {
    final record = await _trashRecord();
    if (record == null || !record.containsKey(name)) return;
    await _writeRecord({...record}..remove(name));
  }

  /// Writes [items], less those no longer in the trash ([keep]: about to be).
  Future<void> _writeRecord(Map<String, Object?> items, {String? keep}) async {
    final there = {for (final e in await _trashEntries()) nfc(e.name)};
    final kept = {
      for (final MapEntry(:key, :value) in items.entries)
        if (key == keep || there.contains(nfc(key))) key: value,
    };
    // Not reported as a change: the trash isn't among the vault's files.
    final onDisk = await _encode(_recordPath, encodeText(prettyJson({'version': 1, 'items': kept})));
    await Vault._guard(_recordPath, () async {
      await fs.createFolder(Vault.trashFolder.value);
      await fs.write(_recordPath.value, onDisk);
    });
  }
}
