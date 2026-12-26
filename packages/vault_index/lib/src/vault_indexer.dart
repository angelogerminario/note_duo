import 'dart:async';

import 'package:vault/vault.dart';

import 'index_queries.dart';
import 'index_runner.dart';
import 'index_types.dart';

/// Keeps an index in step with a [Vault]: a scan on [start] (files whose modification date
/// is unchanged are skipped), then every `Vault.changes` event.
///
/// Reading happens here, parsing and writing in the index's isolate. Work runs one item at a
/// time, in order; scans asked for while one waits are merged. Unreadable files are skipped
/// (and retried on their next change or scan); one file's failure never stops a scan.
final class VaultIndexer {
  VaultIndexer(this.vault, this.index);

  final Vault vault;
  final IndexRunner index;

  /// Notes read and sent to the index per batch.
  static const batchSize = 16;

  StreamSubscription<VaultChange>? _follow;
  Future<void> _tail = Future.value();
  Future<void>? _queuedScan;
  IndexProgress _progress = IndexProgress.idle;
  final _listeners = <MultiStreamController<IndexProgress>>{};

  /// Scans, then keeps following changes until [stop]. Completes when the scan is done;
  /// calling it again while following only rescans.
  Future<void> start() {
    // Listen before scanning so changes made during the scan aren't missed.
    _follow ??= vault.changes.listen((change) => _serial(() => _handle(change)));
    return scan();
  }

  Future<void> stop() async {
    await _follow?.cancel();
    _follow = null;
  }

  /// Re-indexes [path] now (the editor just saved it): removes it when it's gone, rescans for
  /// a folder.
  Future<void> reindex(VaultPath path) => path.isHidden ? Future.value() : _serial(() => _reindex(path));

  /// Completes when the work queued so far is done (a rename plan wants the latest links).
  Future<void> settled() => _serial(() async {});

  /// An incremental full scan.
  Future<void> scan() => _queuedScan ??= _serial(() {
        _queuedScan = null;
        return _scan();
      });

  /// The current progress first, then every change.
  Stream<IndexProgress> get progress => Stream.multi((controller) {
        controller.add(_progress);
        _listeners.add(controller);
        controller.onCancel = () => _listeners.remove(controller);
      });

  Future<T> _serial<T>(Future<T> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _scan() async {
    final List<VaultItem> items;
    try {
      items = await vault.allItems();
    } on VaultException {
      _publish(IndexProgress.idle);
      return;
    }
    final files = [for (final i in items) if (!i.isFolder && !i.path.isHidden) i];
    final present = {for (final f in files) f.path};
    final stamps = await index.stamps();
    for (final stale in stamps.keys.where((p) => !present.contains(p))) {
      await _quietly(() => index.remove(stale));
    }
    final pending = [
      for (final f in files)
        if (stamps[f.path] != f.modified.microsecondsSinceEpoch) f,
    ];
    final total = pending.length;
    _publish(total == 0 ? IndexProgress.idle : IndexProgress(0, total));
    for (var done = 0; done < total; done += batchSize) {
      final end = done + batchSize > total ? total : done + batchSize;
      await _indexBatch(pending.sublist(done, end));
      _publish(end >= total ? IndexProgress.idle : IndexProgress(end, total));
    }
  }

  Future<void> _indexBatch(List<VaultItem> items) async {
    final notes = <(VaultPath, DateTime, String)>[];
    for (final item in items) {
      if (item.kind == VaultItemKind.note) {
        final text = await _read(item.path);
        if (text != null) notes.add((item.path, item.modified, text));
      } else {
        await _indexItem(item);
      }
    }
    if (notes.isNotEmpty) await _quietly(() => index.indexNotes(notes));
  }

  Future<String?> _read(VaultPath path) async {
    try {
      return await vault.readText(path);
    } on VaultException {
      return null;
    }
  }

  Future<void> _reindex(VaultPath path) async {
    final VaultItem item;
    try {
      item = await vault.item(path);
    } on VaultNotFound {
      await _quietly(() => index.remove(path));
      return;
    } on VaultException {
      return;
    }
    if (item.isFolder) return _scan();
    await _indexItem(item);
  }

  Future<void> _indexItem(VaultItem item) async {
    if (item.kind == VaultItemKind.canvas) {
      final text = await _read(item.path);
      return _quietly(() => index.upsertFile(item.path, item.kind, item.modified, text: text));
    }
    if (item.kind != VaultItemKind.note) {
      return _quietly(() => index.upsertFile(item.path, item.kind, item.modified));
    }
    final text = await _read(item.path);
    if (text != null) await _quietly(() => index.indexNote(item.path, item.modified, text));
  }

  /// Vault events come per item (a folder's contents each get their own), so folders need
  /// no work of their own.
  Future<void> _handle(VaultChange change) async {
    switch (change) {
      case VaultCreated(:final path) || VaultModified(:final path):
        if (path.isHidden) return;
        final item = await _itemOrNull(path);
        if (item == null || item.isFolder) return;
        await _indexItem(item);
      case VaultDeleted(:final path):
        if (!path.isHidden) await _quietly(() => index.remove(path));
      case VaultMoved(:final from, :final to):
        if (to.isHidden) {
          if (!from.isHidden) await _quietly(() => index.remove(from));
          return;
        }
        if (!from.isHidden) await _quietly(() => index.move(from, to));
        // A move keeps the modification date: only a file the index didn't have is read.
        final item = await _itemOrNull(to);
        if (item == null || item.isFolder) return;
        final stored = await index.modifiedDate(to);
        if (stored?.microsecondsSinceEpoch != item.modified.microsecondsSinceEpoch) await _indexItem(item);
      case VaultRescanNeeded():
        await _scan();
    }
  }

  Future<VaultItem?> _itemOrNull(VaultPath path) async {
    try {
      return await vault.item(path);
    } on VaultException {
      return null;
    }
  }

  /// Index errors for one item never stop the work.
  static Future<void> _quietly(Future<void> Function() body) async {
    try {
      await body();
    } on Object {
      // Retried on the item's next change or scan.
    }
  }

  void _publish(IndexProgress progress) {
    if (progress == _progress) return;
    _progress = progress;
    for (final l in _listeners) {
      l.add(progress);
    }
  }
}
