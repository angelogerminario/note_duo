import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import 'page_space.dart';

// What a PDF says besides its pages' drawing: its contents (the bookmarks readers list beside
// it) and where a text is on a page.

/// A line of a PDF's contents: its title, how deep it is (0: a chapter), the page it goes to
/// (null: none in this PDF) and how far down that page as shown (0: its top).
typedef PdfContentsLine = ({String title, int depth, int? page, double top});

/// [doc]'s contents, in reading order; empty when it has none. A list that points back at
/// itself, or one endlessly long, is cut short.
List<PdfContentsLine> pdfContents(PDFium pdfium, FPDF_DOCUMENT doc, PdfPageBox? Function(int page) boxOf) {
  const most = 5000, deepest = 12;
  final lines = <PdfContentsLine>[], seen = <int>{};
  void walk(FPDF_BOOKMARK parent, int depth) {
    var mark = pdfium.FPDFBookmark_GetFirstChild(doc, parent);
    while (mark != nullptr && lines.length < most && seen.add(mark.address)) {
      final (page, top) = _goesTo(pdfium, doc, mark, boxOf);
      lines.add((title: _title(pdfium, mark), depth: depth, page: page, top: top));
      if (depth < deepest) walk(mark, depth + 1);
      mark = pdfium.FPDFBookmark_GetNextSibling(doc, mark);
    }
  }

  walk(nullptr, 0);
  return lines;
}

/// Titles are UTF-16LE, ended by a 0; line ends and runs of spaces read as one space.
String _title(PDFium pdfium, FPDF_BOOKMARK mark) => using((a) {
  final bytes = pdfium.FPDFBookmark_GetTitle(mark, nullptr, 0);
  if (bytes < 2) return '';
  final buffer = a<Uint16>((bytes + 1) ~/ 2);
  pdfium.FPDFBookmark_GetTitle(mark, buffer.cast(), bytes);
  return String.fromCharCodes(
    buffer.asTypedList(bytes ~/ 2 - 1),
  ).replaceAll(RegExp(r'[\s\u0000-\u001f]+'), ' ').trim();
});

(int?, double) _goesTo(
  PDFium pdfium,
  FPDF_DOCUMENT doc,
  FPDF_BOOKMARK mark,
  PdfPageBox? Function(int page) boxOf,
) {
  var dest = pdfium.FPDFBookmark_GetDest(doc, mark);
  if (dest == nullptr) {
    final action = pdfium.FPDFBookmark_GetAction(mark);
    if (action != nullptr) dest = pdfium.FPDFAction_GetDest(doc, action);
  }
  if (dest == nullptr) return (null, 0);
  final page = pdfium.FPDFDest_GetDestPageIndex(doc, dest);
  if (page < 0 || page >= pdfium.FPDF_GetPageCount(doc)) return (null, 0);
  return using((a) {
    final hasX = a<FPDF_BOOL>(), hasY = a<FPDF_BOOL>(), hasZoom = a<FPDF_BOOL>();
    final x = a<FS_FLOAT>(), y = a<FS_FLOAT>(), zoom = a<FS_FLOAT>();
    final placed = pdfium.FPDFDest_GetLocationInPage(dest, hasX, hasY, hasZoom, x, y, zoom) != 0;
    if (!placed || hasY.value == 0) return (page, 0.0);
    final box = boxOf(page);
    if (box == null) return (page, 0.0);
    final (_, top) = box.fromPdf(hasX.value == 0 ? box.left : x.value, y.value);
    return (page, top.clamp(0.0, box.shownSize.$2).toDouble());
  });
}

/// A match on a page: its boxes (`left, top, right, bottom` in the page's points as shown, one box a
/// line of it) and the words around it on one line, the match from `from` to `to` in `text`.
typedef PdfFound = ({Float64List boxes, String text, int from, int to});

/// How many characters are read before and after a match for its words.
const _around = 120;

/// Where [query] is on [page], in any case, in the page's reading order.
List<PdfFound> findOnPage(PDFium pdfium, FPDF_PAGE page, PdfPageBox box, String query) {
  if (query.isEmpty) return const [];
  final text = pdfium.FPDFText_LoadPage(page);
  if (text == nullptr) return const [];
  try {
    return using((a) {
      final units = query.codeUnits, what = a<Uint16>(units.length + 1);
      what.asTypedList(units.length + 1)
        ..setAll(0, units)
        ..[units.length] = 0;
      final search = pdfium.FPDFText_FindStart(text, what.cast(), 0, 0);
      if (search == nullptr) return const <PdfFound>[];
      final sides = [for (var i = 0; i < 4; i++) a<Double>()];
      final matches = <PdfFound>[];
      final length = pdfium.FPDFText_CountChars(text);
      String words(int from, int to) => _words(pdfium, text, from.clamp(0, length), to.clamp(0, length), a);
      try {
        while (pdfium.FPDFText_FindNext(search) != 0) {
          final from = pdfium.FPDFText_GetSchResultIndex(search), count = pdfium.FPDFText_GetSchCount(search);
          final boxes = <double>[];
          for (var i = 0, n = pdfium.FPDFText_CountRects(text, from, count); i < n; i++) {
            final [left, top, right, bottom] = sides;
            if (pdfium.FPDFText_GetRect(text, i, left, top, right, bottom) == 0) continue;
            final (x0, y0) = box.fromPdf(left.value, top.value);
            final (x1, y1) = box.fromPdf(right.value, bottom.value);
            boxes.addAll([x0 < x1 ? x0 : x1, y0 < y1 ? y0 : y1, x0 < x1 ? x1 : x0, y0 < y1 ? y1 : y0]);
          }
          if (boxes.isEmpty) continue;
          final before = words(from - _around, from), match = words(from, from + count);
          matches.add((
            boxes: Float64List.fromList(boxes),
            text: '$before$match${words(from + count, from + count + _around)}',
            from: before.length,
            to: before.length + match.length,
          ));
        }
      } finally {
        pdfium.FPDFText_FindClose(search);
      }
      return matches;
    });
  } finally {
    pdfium.FPDFText_ClosePage(text);
  }
}

/// [text]'s characters from [from] to [to], line ends and other gaps as one space.
String _words(PDFium pdfium, FPDF_TEXTPAGE text, int from, int to, Allocator a) {
  if (to <= from) return '';
  final buffer = a<Uint16>(to - from + 1);
  final written = pdfium.FPDFText_GetText(text, from, to - from, buffer.cast());
  if (written < 2) return ''; // the ending 0 counts
  return String.fromCharCodes(buffer.asTypedList(written - 1)).replaceAll(RegExp(r'[\s\u0000-\u001f]+'), ' ');
}
