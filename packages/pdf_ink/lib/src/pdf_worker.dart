import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pdfium_dart/pdfium_dart.dart';

import 'ink_on_pdf.dart';
import 'pdf_file.dart';
import 'pdf_read.dart';
import 'pdf_render.dart';

/// A PDF open in a [PdfWorker]: its id there and its pages' sizes as shown (points, `width,
/// height` pairs); opened from a file ([PdfWorker.openFile]), its [length] in bytes then and
/// whether the app may write on it.
final class OpenPdf {
  const OpenPdf(this.id, this.sizes, {this.length = 0, this.writable = false});

  final int id;
  final Float64List sizes;
  final int length;
  final bool writable;

  int get pageCount => sizes.length ~/ 2;
  (double, double) size(int page) => (sizes[2 * page], sizes[2 * page + 1]);
}

/// PDFium on an isolate of its own: PDFium isn't thread-safe and its work (opening a long
/// PDF, drawing a page, writing ink) takes a while, so every call goes through this one
/// isolate, in turn, off the UI isolate. PDFium is this process's (`getPdfium`): bundled by
/// `pdfium_flutter` in the app, downloaded by `pdfium_dart`'s build hook under `dart test`.
final class PdfWorker {
  PdfWorker._(this._isolate, this._replies) {
    _replies.listen(_message);
  }

  final Isolate _isolate;
  final ReceivePort _replies;
  final _requests = Completer<SendPort>();
  final _waiting = <int, Completer<Object?>>{};
  var _next = 0;
  var _stopped = false;

  /// A worker, its isolate started (PDFium is set up on the first request's way).
  static Future<PdfWorker> start() async {
    final replies = ReceivePort();
    final isolate = await Isolate.spawn(_serve, replies.sendPort, debugName: 'PDFium');
    return PdfWorker._(isolate, replies);
  }

  void _message(Object? message) {
    if (message is SendPort) return _requests.complete(message);
    if (message is! List || message.length != 3) return;
    final [id as int, result, error] = message;
    final waiting = _waiting.remove(id);
    if (waiting == null) return;
    if (error == _changed) return waiting.completeError(const PdfChangedOnDisk());
    error == null ? waiting.complete(result) : waiting.completeError(StateError('$error'));
  }

  Future<Object?> _ask(String op, Object? args) async {
    if (_stopped) throw StateError('The PDF worker has stopped.');
    final id = _next++;
    final done = _waiting[id] = Completer<Object?>();
    (await _requests.future).send([id, op, args]);
    return done.future;
  }

  /// Opens the PDF in [bytes]; null when PDFium can't (damaged, a password). [close] it after.
  Future<OpenPdf?> open(Uint8List bytes) async {
    final r = await _ask('open', TransferableTypedData.fromList([bytes]));
    if (r case [final int id, final Float64List sizes]) return OpenPdf(id, sizes);
    return null;
  }

  /// Opens the PDF file at [path] to show and write on ([PdfFile]): the open PDF, or the
  /// [PdfProblem] that kept it shut ([password] opens a locked one). [close] it after.
  Future<Object> openFile(String path, {String? password}) async {
    final r = await _ask('openFile', [path, password]);
    if (r case [final int id, final Float64List sizes, final int length, final bool writable]) {
      return OpenPdf(id, sizes, length: length, writable: writable);
    }
    return PdfProblem.values.byName(r! as String);
  }

  Future<void> close(OpenPdf pdf) async {
    if (!_stopped) await _ask('close', pdf.id);
  }

  /// [page] of [pdf] drawn [width] × [height] pixels on white: `BGRA` bytes, row after row; null
  /// when the page can't be drawn.
  Future<Uint8List?> render(OpenPdf pdf, int page, int width, int height) async {
    final r = await _ask('render', [pdf.id, page, width, height]);
    return r is TransferableTypedData ? r.materialize().asUint8List() : null;
  }

  /// [PdfFile.render] on a PDF opened with [openFile].
  Future<Uint8List?> renderTile(OpenPdf pdf, int page, double scale, int x, int y, int width, int height) async {
    final r = await _ask('tile', [pdf.id, page, scale, x, y, width, height]);
    return r is TransferableTypedData ? r.materialize().asUint8List() : null;
  }

  /// [PdfFile.pageInk] on a PDF opened with [openFile].
  Future<PdfPageInk?> pageInk(OpenPdf pdf, int page) async => await _ask('page', [pdf.id, page]) as PdfPageInk?;

  /// [PdfFile.contents] of a PDF opened with [openFile].
  Future<List<PdfContentsLine>> contents(OpenPdf pdf) async =>
      await _ask('contents', pdf.id) as List<PdfContentsLine>? ?? const [];

  /// [PdfFile.find] on a PDF opened with [openFile]: a page at a time, so drawing goes on between.
  Future<List<PdfFound>> find(OpenPdf pdf, int page, String query) async =>
      await _ask('find', [pdf.id, page, query]) as List<PdfFound>? ?? const [];

  /// [savePdfFile]: [PdfChangedOnDisk] when the file isn't [length] bytes long any more.
  Future<PdfSaved> save(String path, int length, Map<int, PdfPageChange> changes) async {
    final r = await _ask('save', [path, length, changes]);
    final [bytes as TransferableTypedData, whole as bool] = r! as List;
    return (bytes: bytes.materialize().asUint8List(), whole: whole);
  }

  /// [drawOnPdf] for [job]: the PDF with its shapes, or null.
  Future<Uint8List?> drawInk(InkPdfJob job) async {
    final r = await _ask('ink', job);
    return r is TransferableTypedData ? r.materialize().asUint8List() : null;
  }

  /// Stops the isolate; what is waiting fails.
  void stop() {
    if (_stopped) return;
    _stopped = true;
    _isolate.kill(priority: Isolate.immediate);
    _replies.close();
    for (final w in _waiting.values) {
      w.completeError(StateError('The PDF worker has stopped.'));
    }
    _waiting.clear();
  }
}

const _changed = 'changed-on-disk';

/// The worker's side: PDFium set up once, then each request in turn.
void _serve(SendPort out) {
  final pdfium = getPdfium()..FPDF_InitLibrary();
  final docs = <int, (FPDF_DOCUMENT, Pointer<Uint8>)>{};
  final files = <int, PdfFile>{};
  var next = 0;
  final inbox = ReceivePort();
  out.send(inbox.sendPort);
  TransferableTypedData? pixels(Uint8List? bytes) => bytes == null ? null : TransferableTypedData.fromList([bytes]);
  inbox.listen((message) {
    final [id as int, op as String, args] = message as List;
    Object? result;
    String? error;
    try {
      result = switch (op) {
        'open' => () {
          final bytes = (args! as TransferableTypedData).materialize().asUint8List();
          final pdf = openPdf(pdfium, bytes);
          if (pdf == null) return null;
          docs[next] = pdf;
          return [next++, pageSizes(pdfium, pdf.$1)];
        }(),
        'openFile' => () {
          final [path as String, password as String?] = args! as List;
          final opened = PdfFile.open(pdfium, path, password: password);
          if (opened is! PdfFile) return (opened as PdfProblem).name;
          files[next] = opened;
          return [next++, opened.info.sizes, opened.info.length, opened.info.writable];
        }(),
        'close' => () {
          if (docs.remove(args) case final pdf?) closePdf(pdfium, pdf);
          files.remove(args)?.close();
          return null;
        }(),
        'render' => () {
          final [doc as int, page as int, w as int, h as int] = args! as List;
          final pdf = docs[doc];
          return pixels(pdf == null ? null : renderPage(pdfium, pdf.$1, page, w, h));
        }(),
        'tile' => () {
          final [doc as int, page as int, scale as double, x as int, y as int, w as int, h as int] = args! as List;
          return pixels(files[doc]?.render(page, scale, x, y, w, h));
        }(),
        'page' => () {
          final [doc as int, page as int] = args! as List;
          return files[doc]?.pageInk(page);
        }(),
        'contents' => files[args]?.contents(),
        'find' => () {
          final [doc as int, page as int, query as String] = args! as List;
          return files[doc]?.find(page, query);
        }(),
        'save' => () {
          final [path as String, length as int, changes as Map<int, PdfPageChange>] = args! as List;
          final saved = savePdfFile(pdfium, path, length, changes);
          return [TransferableTypedData.fromList([saved.bytes]), saved.whole];
        }(),
        'ink' => () {
          final bytes = drawOnPdfJob(args! as InkPdfJob);
          return bytes == null ? null : TransferableTypedData.fromList([bytes]);
        }(),
        _ => throw ArgumentError('Unknown PDF request: $op'),
      };
    } on PdfChangedOnDisk {
      error = _changed;
    } on Object catch (e) {
      error = '$e';
    }
    out.send([id, result, error]);
  });
}
