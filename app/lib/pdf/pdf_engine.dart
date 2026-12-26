import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:vault/vault.dart';

import '../services/services.dart';

// What the PDF view needs of PDFium and of the vault (docs/formats/PDF.md): the file read
// from disk as pages are needed (a long PDF opens at once), drawn in tiles on the PDF worker,
// and its strokes saved as updates appended to it. Widget tests use a fake.

/// A PDF open to show and to write on.
abstract interface class PdfSource {
  /// Its pages' sizes as shown, in points: `width, height` pairs.
  Float64List get sizes;

  /// Whether the app may write on it: not password-protected, annotations allowed.
  bool get writable;

  /// Page [page]'s box and the app's strokes on it; null when it can't be read.
  Future<PdfPageInk?> pageInk(int page);

  /// The [width] × [height] pixels from ([x], [y]) of page [page] drawn at [scale] pixels a
  /// point, BGRA; null when it can't be drawn.
  Future<Uint8List?> renderTile(int page, double scale, int x, int y, int width, int height);

  /// Its contents (the bookmarks), in order; empty when it has none.
  Future<List<PdfContentsLine>> contents();

  /// Where [query] is on page [page], in any case: each match's boxes (`left, top, right, bottom`
  /// in the page's points).
  Future<List<PdfFound>> find(int page, String query);

  /// Writes [changes] (page → its change) into the file, an update appended. Throws
  /// [VaultFileChanged] or [PdfChangedOnDisk], having written nothing, when the file changed
  /// elsewhere since it was read.
  Future<void> save(Map<int, PdfPageChange> changes);

  /// Whether the file is no longer the one read (another app or device wrote it).
  Future<bool> changedOnDisk();

  /// Reads the file again; a [PdfProblem] when it can't be.
  Future<PdfProblem?> reopen();

  Future<void> close();
}

abstract interface class PdfEngine {
  /// [path] opened: a [PdfSource], or a [PdfProblem] ([password] opens a locked one, to read).
  /// Throws the vault's errors (not found).
  Future<Object> open(VaultPath path, {String? password});
}

/// The open vault's PDFs through the app's PDFium worker; null while no vault is open.
final pdfEngineProvider = Provider<PdfEngine?>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  final files = ref.watch(readableFilesProvider);
  if (session == null || files == null || session.isClosed) return null;
  return _WorkerEngine(ref.watch(pdfWorkerProvider.future), session.vault, files);
});

final class _WorkerEngine implements PdfEngine {
  _WorkerEngine(this._worker, this._vault, this._files);

  final Future<PdfWorker> _worker;
  final Vault _vault;
  final ReadableFiles _files;

  @override
  Future<Object> open(VaultPath path, {String? password}) async {
    final source = _WorkerSource(await _worker, _vault, _files, path, password);
    final problem = await source._open();
    return problem ?? source;
  }
}

/// The file on disk: the vault's own, or in an encrypted local vault a decrypted copy, kept in
/// step with each save (the vault writes the file whole, encrypted).
final class _WorkerSource implements PdfSource {
  _WorkerSource(this._worker, this._vault, this._files, this._path, this._password);

  final PdfWorker _worker;
  final Vault _vault;
  final ReadableFiles _files;
  final VaultPath _path;
  final String? _password;

  ReadableFile? _file;
  OpenPdf? _pdf;
  bool _copy = false;

  /// The file's plain length, as the PDF worker and the vault check it.
  int _length = 0;

  /// The file on disk as last read or written by us: its size and time.
  (int, DateTime?)? _disk;

  Future<PdfProblem?> _open() async {
    _copy = _files.encrypted();
    final file = await _files.open(_path);
    final Object opened;
    try {
      opened = await _worker.openFile(file.path, password: _password);
    } on Object {
      await file.done();
      rethrow;
    }
    if (opened is! OpenPdf) {
      await file.done();
      return opened as PdfProblem;
    }
    _file = file;
    _pdf = opened;
    _length = opened.length;
    await _remember();
    return null;
  }

  Future<void> _remember() async {
    final item = await _vault.item(_path);
    _disk = (item.size, item.modified);
  }

  OpenPdf get _doc => _pdf ?? (throw StateError('The PDF is closed.'));

  @override
  Float64List get sizes => _pdf?.sizes ?? Float64List(0);

  @override
  bool get writable => _pdf?.writable ?? false;

  @override
  Future<PdfPageInk?> pageInk(int page) async => _pdf == null ? null : _worker.pageInk(_doc, page);

  @override
  Future<Uint8List?> renderTile(int page, double scale, int x, int y, int width, int height) async =>
      _pdf == null ? null : _worker.renderTile(_doc, page, scale, x, y, width, height);

  @override
  Future<List<PdfContentsLine>> contents() async => _pdf == null ? const [] : _worker.contents(_doc);

  @override
  Future<List<PdfFound>> find(int page, String query) async =>
      _pdf == null ? const [] : _worker.find(_doc, page, query);

  @override
  Future<void> save(Map<int, PdfPageChange> changes) async {
    final file = _file ?? (throw StateError('The PDF is closed.'));
    final saved = await _worker.save(file.path, _length, changes);
    if (saved.whole) {
      // PDFium repaired a damaged PDF: the file written whole, then read again.
      await _vault.write(_path, saved.bytes);
      if (_copy) await File(file.path).writeAsBytes(saved.bytes, flush: true);
      _length = saved.bytes.length;
      await _remember();
      await _reread();
      return;
    }
    await _vault.append(_path, saved.bytes, length: _length);
    if (_copy) {
      final copy = await File(file.path).open(mode: FileMode.append);
      try {
        await copy.writeFrom(saved.bytes);
      } finally {
        await copy.close();
      }
    }
    _length += saved.bytes.length;
    await _remember();
  }

  @override
  Future<bool> changedOnDisk() async {
    try {
      final item = await _vault.item(_path);
      return (item.size, item.modified) != _disk;
    } on VaultNotFound {
      return true;
    }
  }

  @override
  Future<PdfProblem?> reopen() async {
    await _release();
    try {
      return await _open();
    } on VaultException {
      return PdfProblem.damaged;
    }
  }

  /// The worker's document opened again on the same file (after a whole save).
  Future<void> _reread() async {
    final pdf = _pdf, file = _file;
    if (pdf == null || file == null) return;
    await _worker.close(pdf);
    final opened = await _worker.openFile(file.path, password: _password);
    _pdf = opened is OpenPdf ? opened : null;
  }

  Future<void> _release() async {
    final pdf = _pdf, file = _file;
    _pdf = null;
    _file = null;
    if (pdf != null) await _worker.close(pdf);
    if (file != null) await file.done();
  }

  @override
  Future<void> close() => _release();
}
