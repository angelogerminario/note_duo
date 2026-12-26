import 'dart:math';

import 'package:flutter/foundation.dart';

/// Where a vault's folder is.
enum VaultKind {
  /// A folder in the app's Documents, made by the app.
  builtIn,

  /// A folder the user picked in Files (iCloud Drive, an Obsidian vault…), reached through a
  /// security-scoped bookmark. Edited in place, or only read ([VaultRecord.editable]).
  folder,

  /// A git clone in the app's Documents (it opens like a built-in vault).
  git;

  static VaultKind? named(Object? name) => values.where((k) => k.name == name).firstOrNull;
}

/// One vault the user added. Device state: stored in Application Support, never in a vault.
@immutable
final class VaultRecord {
  const VaultRecord({
    required this.id,
    required this.kind,
    required this.name,
    this.folderName,
    this.bookmark,
    this.path,
    this.editable = false,
  });

  /// A new random id (names the vault's index cache).
  static String newId() {
    final random = Random.secure();
    return [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// Stable for the vault's life on this device.
  final String id;
  final VaultKind kind;

  /// Shown in the vault list.
  final String name;

  /// [VaultKind.builtIn] and [VaultKind.git]: the folder's name inside Documents (the
  /// container path changes between installs, so only the name is stored).
  final String? folderName;

  /// [VaultKind.folder]: the security-scoped bookmark, base64.
  final String? bookmark;

  /// [VaultKind.folder]: where the bookmark last resolved (for display).
  final String? path;

  /// [VaultKind.folder]: whether its files may be changed (`folder_guard.dart`). Looked up again
  /// each time the folder opens; kept only so that the list of vaults can say it.
  final bool editable;

  bool get isReadOnly => kind == VaultKind.folder && !editable;

  VaultRecord copyWith({VaultKind? kind, String? name, String? bookmark, String? path, bool? editable}) =>
      VaultRecord(
        id: id,
        kind: kind ?? this.kind,
        name: name ?? this.name,
        folderName: folderName,
        bookmark: bookmark ?? this.bookmark,
        path: path ?? this.path,
        editable: editable ?? this.editable,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    'folder': ?folderName,
    'bookmark': ?bookmark,
    'path': ?path,
    if (editable) 'editable': true,
  };

  /// Null for an entry this version can't use (a kind from a newer app, missing fields).
  static VaultRecord? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], name = json['name'], kind = VaultKind.named(json['kind']);
    if (id is! String || id.isEmpty || name is! String || kind == null) return null;
    String? text(String key) => json[key] is String ? json[key] as String : null;
    final record = VaultRecord(
      id: id,
      kind: kind,
      name: name,
      folderName: text('folder'),
      bookmark: text('bookmark'),
      path: text('path'),
      editable: json['editable'] == true,
    );
    final usable = switch (kind) {
      VaultKind.builtIn || VaultKind.git => record.folderName?.isNotEmpty ?? false,
      VaultKind.folder => record.bookmark?.isNotEmpty ?? false,
    };
    return usable ? record : null;
  }

  @override
  bool operator ==(Object other) =>
      other is VaultRecord &&
      other.id == id &&
      other.kind == kind &&
      other.name == name &&
      other.folderName == folderName &&
      other.bookmark == bookmark &&
      other.path == path &&
      other.editable == editable;

  @override
  int get hashCode => Object.hash(id, kind, name, folderName, bookmark, path, editable);

  @override
  String toString() => 'VaultRecord($id, ${kind.name}, $name)';
}

/// Every vault the user added, in the order they were added, and the one that is open.
@immutable
final class VaultList {
  const VaultList([this.vaults = const [], this.currentId]);

  static const empty = VaultList();
  static const formatVersion = 1;

  final List<VaultRecord> vaults;

  /// The vault to open at launch; null before the first one is made.
  final String? currentId;

  VaultRecord? get current => currentId == null ? null : byId(currentId!);

  VaultRecord? byId(String id) => vaults.where((v) => v.id == id).firstOrNull;

  /// [record] added (or replaced, by id) and made current.
  VaultList withCurrent(VaultRecord record) => VaultList(_upsert(record), record.id);

  /// [record] replaced by id (a refreshed bookmark, a new name); nothing if it isn't listed.
  VaultList updated(VaultRecord record) =>
      byId(record.id) == null ? this : VaultList(_upsert(record), currentId);

  /// The list without vault [id]; the current vault stays current.
  VaultList without(String id) => VaultList([
    for (final v in vaults)
      if (v.id != id) v,
  ], currentId == id ? null : currentId);

  List<VaultRecord> _upsert(VaultRecord record) {
    final i = vaults.indexWhere((v) => v.id == record.id);
    return i < 0 ? [...vaults, record] : ([...vaults]..[i] = record);
  }

  Map<String, Object?> toJson() => {
    'version': formatVersion,
    'current': ?currentId,
    'vaults': [for (final v in vaults) v.toJson()],
  };

  /// Unusable entries are dropped; a current id that isn't listed is forgotten.
  factory VaultList.fromJson(Map<String, Object?> json) {
    final raw = json['vaults'];
    final vaults = [
      if (raw is List)
        for (final entry in raw) ?VaultRecord.fromJson(entry),
    ];
    final current = json['current'];
    final known = current is String && vaults.any((v) => v.id == current);
    return VaultList(vaults, known ? current : null);
  }

  @override
  bool operator ==(Object other) =>
      other is VaultList && other.currentId == currentId && listEquals(other.vaults, vaults);

  @override
  int get hashCode => Object.hash(currentId, Object.hashAll(vaults));
}
