import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import 'ink_on_pdf.dart' show pageBox;
import 'page_space.dart';
import 'pdf_annots.dart';
import 'pdf_read.dart';
import 'pdf_render.dart' show drawable, pageSizes;

// A PDF file opened to show and to write on (docs/formats/PDF.md): PDFium reads it from disk
// as it needs (a long PDF opens at once: only its cross-reference table is read), a few pages
// stay loaded (drawing a page's tiles parses it once), and a save is an update appended.

/// Why a PDF didn't open.
enum PdfProblem { password, damaged }

/// What opening a PDF file found: its pages' sizes as shown (`width, height` pairs), its
/// length in bytes, and whether the app may write on it.
typedef PdfFileInfo = ({Float64List sizes, int length, bool writable});

/// A page's box as shown and the app's strokes on it.
typedef PdfPageInk = ({PdfPageBox box, List<PdfInk> ink});

/// The changes a save writes on one page: strokes to add, ids to remove (a changed stroke is
/// both, with the same id: removals go first).
typedef PdfPageChange = ({List<PdfInk> add, Set<String> remove});

/// A save's result: the update to append to the file (`whole` false), or the whole file
/// (`whole` true: PDFium couldn't write an update on it, a damaged PDF it repaired).
typedef PdfSaved = ({Uint8List bytes, bool whole});

/// The PDF changed on disk since it was read: the save wrote nothing.
final class PdfChangedOnDisk implements Exception {
  const PdfChangedOnDisk();
  @override
  String toString() => 'The PDF changed on disk.';
}

/// A PDF file open in PDFium (on the PDF worker's isolate).
final class PdfFile {
  PdfFile._(this._pdfium, this.doc, this.info, this._bytes);

  final PDFium _pdfium;
  final FPDF_DOCUMENT doc;
  final PdfFileInfo info;

  /// The whole file, where PDFium reads it from memory ([open]'s `inMemory`); else [nullptr].
  final Pointer<Uint8> _bytes;

  /// The pages loaded, the last used last; the app's strokes hidden on each.
  final _pages = <int, (FPDF_PAGE, PdfPageBox, List<PdfInk>)>{};
  static const _keep = 6;

  /// [path] opened (an update the app left unfinished cut off first, [repairTail]); a [PdfProblem] when
  /// PDFium can't open it. [password] opens a locked one ([PdfProblem.password] when it is the
  /// wrong one, or missing); it is only read then, never written on.
  ///
  /// [inMemory] (Windows, up to [_mostInMemory]): the file is read whole and let go. PDFium keeps
  /// the one it reads open, and Windows then lets nobody rename it, move it to the trash or put a
  /// newer one in its place (a sync).
  static Object open(PDFium pdfium, String path, {String? password, bool? inMemory}) {
    repairTail(path);
    final (bytes, size) = (inMemory ?? Platform.isWindows) ? _whole(path) : (nullptr, 0);
    final doc = using((a) {
      final secret = password == null ? nullptr : password.toNativeUtf8(allocator: a).cast<Char>();
      return bytes == nullptr
          ? pdfium.FPDF_LoadDocument(path.toNativeUtf8(allocator: a).cast(), secret)
          : pdfium.FPDF_LoadMemDocument64(bytes.cast(), size, secret);
    });
    if (doc == nullptr) {
      // First of all: the next call may clear it. On Windows it is gone already (PDFium keeps it in the
      // thread's last error, which Dart's own calls write over), so the file is asked.
      final error = pdfium.FPDF_GetLastError();
      final locked = Platform.isWindows
          ? bytes != nullptr && saysEncrypted(bytes.asTypedList(size))
          : error == FPDF_ERR_PASSWORD;
      if (bytes != nullptr) malloc.free(bytes);
      return locked ? PdfProblem.password : PdfProblem.damaged;
    }
    // Encrypted (even without a password to open it): read only. Else the permissions must allow
    // annotations (bit 6).
    final encrypted = pdfium.FPDF_GetSecurityHandlerRevision(doc) != -1;
    final writable = !encrypted && (pdfium.FPDF_GetDocPermissions(doc) & 0x20) != 0;
    final length = bytes == nullptr ? File(path).lengthSync() : size;
    return PdfFile._(pdfium, doc, (sizes: pageSizes(pdfium, doc), length: length, writable: writable), bytes);
  }

  /// Whether a PDF's [bytes] name an encryption (`/Encrypt`, in its trailer: near the end, mostly).
  static bool saysEncrypted(Uint8List bytes) {
    final word = '/Encrypt'.codeUnits;
    for (var at = bytes.length - word.length; at >= 0; at--) {
      var i = 0;
      while (i < word.length && bytes[at + i] == word[i]) {
        i++;
      }
      if (i == word.length) return true;
    }
    return false;
  }

  static const _mostInMemory = 512 << 20;

  /// The file at [path] in memory of its own, and its length; [nullptr] for one too long, or that
  /// can't be read (PDFium then says what is wrong with it).
  static (Pointer<Uint8>, int) _whole(String path) {
    try {
      final file = File(path);
      if (file.lengthSync() > _mostInMemory) return (nullptr, 0);
      final read = file.readAsBytesSync();
      final bytes = malloc<Uint8>(read.length);
      bytes.asTypedList(read.length).setAll(0, read);
      return (bytes, read.length);
    } on FileSystemException {
      return (nullptr, 0);
    }
  }

  (FPDF_PAGE, PdfPageBox, List<PdfInk>)? _page(int index) {
    final kept = _pages.remove(index);
    if (kept != null) return _pages[index] = kept;
    if (index < 0 || index >= info.sizes.length ~/ 2) return null;
    final page = _pdfium.FPDF_LoadPage(doc, index);
    if (page == nullptr) return null;
    final box = using((a) => pageBox(_pdfium, page, a));
    final ink = readPageInk(_pdfium, page, box);
    hideOwnInk(_pdfium, page);
    while (_pages.length >= _keep) {
      final first = _pages.keys.first;
      _pdfium.FPDF_ClosePage(_pages.remove(first)!.$1);
    }
    return _pages[index] = (page, box, ink);
  }

  /// Page [index]'s box and the app's strokes on it; null when it can't be loaded.
  PdfPageInk? pageInk(int index) => switch (_page(index)) {
    (_, final box, final ink)? => (box: box, ink: ink),
    null => null,
  };

  /// The PDF's contents ([pdfContents]).
  List<PdfContentsLine> contents() => pdfContents(_pdfium, doc, (page) => _with(page, (_, box) => box));

  /// Where [query] is on page [index] ([findOnPage]); empty when the page can't be loaded.
  List<PdfFound> find(int index, String query) =>
      _with(index, (page, box) => findOnPage(_pdfium, page, box, query)) ?? const [];

  /// [read] of page [index]: a loaded one, or one loaded for it alone (looking through every page
  /// doesn't push out those being drawn). Null when it can't be loaded.
  T? _with<T>(int index, T Function(FPDF_PAGE page, PdfPageBox box) read) {
    if (_pages[index] case (final page, final box, _)?) return read(page, box);
    if (index < 0 || index >= info.sizes.length ~/ 2) return null;
    final page = _pdfium.FPDF_LoadPage(doc, index);
    if (page == nullptr) return null;
    try {
      return read(page, using((a) => pageBox(_pdfium, page, a)));
    } finally {
      _pdfium.FPDF_ClosePage(page);
    }
  }

  /// Page [index] drawn at [scale] pixels a point, the [width] × [height] pixels from ([x],
  /// [y]) of the whole page's drawing, on white, other apps' annotations included: `BGRA`
  /// bytes, row after row. Null when the page can't be loaded.
  Uint8List? render(int index, double scale, int x, int y, int width, int height) {
    final loaded = _page(index);
    if (loaded == null || !drawable(width, height)) return null;
    final stride = width * 4;
    return using((a) {
      final pixels = a<Uint8>(stride * height);
      final bitmap = _pdfium.FPDFBitmap_CreateEx(width, height, FPDFBitmap_BGRA, pixels.cast(), stride);
      if (bitmap == nullptr) return null;
      try {
        final matrix = a<FS_MATRIX>(), clip = a<FS_RECTF>();
        matrix.ref
          ..a = scale
          ..b = 0
          ..c = 0
          ..d = scale
          ..e = -x.toDouble()
          ..f = -y.toDouble();
        clip.ref
          ..left = 0
          ..top = 0
          ..right = width.toDouble()
          ..bottom = height.toDouble();
        _pdfium
          ..FPDFBitmap_FillRect(bitmap, 0, 0, width, height, 0xffffffff)
          ..FPDF_RenderPageBitmapWithMatrix(bitmap, loaded.$1, matrix, clip, FPDF_ANNOT);
        return Uint8List.fromList(pixels.asTypedList(stride * height));
      } finally {
        _pdfium.FPDFBitmap_Destroy(bitmap);
      }
    });
  }

  void close() {
    for (final (page, _, _) in _pages.values) {
      _pdfium.FPDF_ClosePage(page);
    }
    _pages.clear();
    _pdfium.FPDF_CloseDocument(doc);
    if (_bytes != nullptr) malloc.free(_bytes);
  }
}

/// [changes] (page index → its change) written on the PDF at [path] as an update: what to
/// append to the file, which must still be [length] bytes long ([PdfChangedOnDisk] if not).
/// The document is read afresh, so what is drawn (the app's strokes hidden) is never saved.
PdfSaved savePdfFile(
  PDFium pdfium,
  String path,
  int length,
  Map<int, PdfPageChange> changes, {
  DateTime? time,
}) {
  if (File(path).lengthSync() != length) throw const PdfChangedOnDisk();
  final doc = using((a) => pdfium.FPDF_LoadDocument(path.toNativeUtf8(allocator: a).cast(), nullptr));
  if (doc == nullptr) throw StateError('PDFium couldn’t open the PDF to save it.');
  try {
    final count = pdfium.FPDF_GetPageCount(doc);
    for (final MapEntry(key: index, value: change) in changes.entries) {
      if (index < 0 || index >= count) continue;
      final page = pdfium.FPDF_LoadPage(doc, index);
      if (page == nullptr) throw StateError('PDFium couldn’t load page ${index + 1}.');
      try {
        final box = using((a) => pageBox(pdfium, page, a));
        removeInk(pdfium, page, change.remove);
        for (final ink in change.add) {
          if (!addInk(pdfium, page, box, ink, time: time)) {
            throw StateError('PDFium couldn’t add a stroke to page ${index + 1}.');
          }
        }
      } finally {
        pdfium.FPDF_ClosePage(page);
      }
    }
    final update = _write(pdfium, doc, FPDF_INCREMENTAL, skip: length);
    if (update != null && _sameStart(path, update, length)) return (bytes: update.tail, whole: false);
    final whole = _write(pdfium, doc, FPDF_NO_INCREMENTAL, skip: 0);
    if (whole == null) throw StateError('PDFium couldn’t save the PDF.');
    return (bytes: whole.tail, whole: true);
  } finally {
    pdfium.FPDF_CloseDocument(doc);
  }
}

/// What a save wrote: everything after the first `skip` bytes, and samples of what it wrote
/// before (the first and the last KB of those), to check they were the file's own.
typedef _Written = ({Uint8List tail, Uint8List head, Uint8List end});

_Written? _write(PDFium pdfium, FPDF_DOCUMENT doc, int flags, {required int skip}) {
  const sample = 1024;
  final tail = BytesBuilder(copy: false), head = BytesBuilder(), end = BytesBuilder();
  var at = 0;
  final write =
      NativeCallable<Int Function(Pointer<FPDF_FILEWRITE_>, Pointer<Void>, UnsignedLong)>.isolateLocal((
        Pointer<FPDF_FILEWRITE_> _,
        Pointer<Void> data,
        int size,
      ) {
        final bytes = data.cast<Uint8>().asTypedList(size);
        for (var i = 0; i < size;) {
          final p = at + i;
          if (p >= skip) {
            tail.add(Uint8List.fromList(bytes.sublist(i)));
            break;
          }
          final run = (skip - p).clamp(0, size - i);
          final piece = bytes.sublist(i, i + run);
          if (p < sample) head.add(piece.sublist(0, (sample - p).clamp(0, piece.length)));
          final endFrom = skip - sample;
          if (p + run > endFrom) end.add(piece.sublist((endFrom - p).clamp(0, piece.length)));
          i += run;
        }
        at += size;
        return 1;
      }, exceptionalReturn: 0);
  final file = calloc<FPDF_FILEWRITE>();
  try {
    file.ref
      ..version = 1
      ..WriteBlock = write.nativeFunction;
    if (pdfium.FPDF_SaveAsCopy(doc, file, flags) == 0 || at < skip) return null;
    return (tail: tail.takeBytes(), head: head.takeBytes(), end: end.takeBytes());
  } finally {
    calloc.free(file);
    write.close();
  }
}

/// Whether an update's first [length] bytes were the file's (its first and last KB checked):
/// PDFium writes a damaged PDF it repaired whole, even when asked for an update.
bool _sameStart(String path, _Written written, int length) {
  final file = File(path).openSync();
  try {
    bool same(int from, Uint8List expected) {
      file.setPositionSync(from);
      final read = file.readSync(expected.length);
      if (read.length != expected.length) return false;
      for (var i = 0; i < read.length; i++) {
        if (read[i] != expected[i]) return false;
      }
      return true;
    }

    return same(0, written.head) && same(length - written.end.length, written.end);
  } finally {
    file.closeSync();
  }
}

/// Cuts off an update the app didn't finish appending to the PDF at [path] (the app stopped
/// while writing): bytes after the last `%%EOF` that start with an object (`N G obj`) and have a stroke of
/// the app's in them. Another app's bytes stay: opening a PDF doesn't change it. True when it cut.
bool repairTail(String path) {
  final RandomAccessFile file;
  try {
    file = File(path).openSync();
  } on FileSystemException {
    return false;
  }
  try {
    final length = file.lengthSync();
    const chunk = 1 << 16;
    var from = length;
    final eof = '%%EOF'.codeUnits;
    // Back a chunk at a time (overlapping by the marker's length) until the last %%EOF.
    while (from > 0) {
      final start = (from - chunk).clamp(0, length);
      file.setPositionSync(start);
      final bytes = file.readSync((from - start + eof.length).clamp(0, length - start));
      for (var i = bytes.length - eof.length; i >= 0; i--) {
        var match = true;
        for (var j = 0; j < eof.length && match; j++) {
          match = bytes[i + j] == eof[j];
        }
        if (!match) continue;
        return _cutAfter(path, file, start + i + eof.length, length);
      }
      if (start == 0) break;
      from = start;
    }
    return false;
  } finally {
    file.closeSync();
  }
}

bool _cutAfter(String path, RandomAccessFile file, int after, int length) {
  if (after >= length) return false;
  file.setPositionSync(after);
  final rest = file.readSync((length - after).clamp(0, 64));
  var i = 0;
  // The end of line after %%EOF stays.
  if (i < rest.length && rest[i] == 0x0D) i++;
  if (i < rest.length && rest[i] == 0x0A) i++;
  final keep = after + i;
  final text = String.fromCharCodes(rest.sublist(i));
  if (!RegExp(r'^\s*\d+\s+\d+\s+obj\b').hasMatch(text)) return false;
  file.setPositionSync(keep);
  if (!String.fromCharCodes(
    file.readSync((length - keep).clamp(0, 4 << 20)),
  ).contains('(${PdfInk.idPrefix}')) {
    return false;
  }
  try {
    final out = File(path).openSync(mode: FileMode.writeOnlyAppend);
    try {
      out.truncateSync(keep);
    } finally {
      out.closeSync();
    }
    return true;
  } on FileSystemException {
    return false; // read only: PDFium reads past it
  }
}
