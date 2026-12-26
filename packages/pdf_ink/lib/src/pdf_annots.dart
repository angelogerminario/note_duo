import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import 'page_space.dart';

// The app's strokes as a PDF's ink annotations (docs/formats/PDF.md): one annotation per
// stroke, its look an appearance stream filling the stroke's outline, the stroke itself in
// that stream's first two lines (comments other readers skip).

/// A stroke on a PDF's page: its id (the annotation's `/NM`) and the stroke, its points in the
/// page's points as shown (from the shown page's top-left corner, its rotation applied).
final class PdfInk {
  const PdfInk(this.id, this.stroke, {this.argb = 0xFF000000, this.opacity = 1});

  final String id;
  final InkStroke stroke;

  /// Its color as drawn on the white page (the annotation's `/C`; the alpha is ignored).
  final int argb;

  /// Its tool's opacity (`/CA`): the highlighter's and the pencil's under 1.
  final double opacity;

  static const idPrefix = 'nd-';

  /// The same stroke (by content; its color as written, not as drawn).
  bool sameAs(PdfInk other) {
    final a = stroke, b = other.stroke;
    if (a.tool != b.tool || a.color?.raw != b.color?.raw || a.width != b.width) return false;
    if (a.points.length != b.points.length) return false;
    for (var i = 0; i < a.points.length; i++) {
      if (a.points[i] != b.points[i]) return false;
    }
    return true;
  }

  @override
  String toString() => 'PdfInk($id, ${stroke.tool.name}, ${stroke.length} points)';
}

const _head = '%NoteDuo-Ink 1 ';
const _pointsHead = '%NoteDuo-Points';

String _n(double v, [int digits = 2]) {
  final s = v.toStringAsFixed(digits);
  // "-0.00" → "0.00"
  return s.startsWith('-') && double.parse(s) == 0 ? s.substring(1) : s;
}

/// The appearance stream's content for [ink] on a page of [box]: the stroke's data, then its
/// outline filled in its color (in user space).
String inkAppearance(PdfInk ink, PdfPageBox box) {
  final s = ink.stroke, out = StringBuffer(_head);
  out.writeln(jsonEncode({'t': s.tool.name, 'c': ?s.color?.raw, 'w': s.width}));
  out.write(_pointsHead);
  for (var i = 0; i + 2 < s.points.length; i += 3) {
    final (x, y) = box.toPdf(s.points[i], s.points[i + 1]);
    out.write(' ${_n(x)} ${_n(y)} ${_n(s.points[i + 2], 3)}');
  }
  out.writeln();
  if (ink.opacity < 1) out.writeln('/GS gs');
  final c = ink.argb;
  out.writeln(
    '${_n(((c >> 16) & 0xff) / 255, 3)} ${_n(((c >> 8) & 0xff) / 255, 3)} ${_n((c & 0xff) / 255, 3)} rg',
  );
  for (final p in InkGeometry.outlineOf(s.tool, s.width, s.points).polygons) {
    if (p.length < 6) continue;
    for (var i = 0; i + 1 < p.length; i += 2) {
      final (x, y) = box.toPdf(p[i], p[i + 1]);
      out.write('${_n(x)} ${_n(y)} ${i == 0 ? 'm' : 'l'} ');
    }
    out.writeln('h');
  }
  out.writeln('f');
  return out.toString();
}

/// The stroke in an appearance stream [inkAppearance] wrote, its points as shown on a page of
/// [box]; null when the stream isn't the app's (another app's ink, or one another app redrew).
InkStroke? strokeFromAppearance(String content, PdfPageBox box) {
  if (!content.startsWith(_head)) return null;
  final lines = content.split('\n');
  if (lines.length < 2 || !lines[1].startsWith(_pointsHead)) return null;
  try {
    final data = jsonDecode(lines[0].substring(_head.length));
    if (data is! Map<String, Object?>) return null;
    final width = data['w'], color = data['c'];
    final numbers = lines[1].substring(_pointsHead.length).trim().split(' ');
    if (numbers.length % 3 != 0 || numbers.length < 3) return null;
    final points = Float64List(numbers.length);
    for (var i = 0; i < numbers.length; i += 3) {
      final (u, v) = box.fromPdf(double.parse(numbers[i]), double.parse(numbers[i + 1]));
      final pressure = double.parse(numbers[i + 2]);
      // `NaN` and `Infinity` parse, and can't be drawn.
      if (!(u.abs() < 1e9 && v.abs() < 1e9 && pressure.isFinite)) return null;
      points
        ..[i] = u
        ..[i + 1] = v
        ..[i + 2] = pressure;
    }
    return InkStroke(
      tool: InkTool.named(data['t'] as String?),
      color: color is String && color.isNotEmpty ? CanvasColor(color) : null,
      width: width is num && width > 0 && width < 1e6 ? width.toDouble() : 3,
      points: points,
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

Pointer<UnsignedShort> _wide(String s, Arena arena) {
  final p = arena<UnsignedShort>(s.length + 1);
  final units = p.cast<Uint16>().asTypedList(s.length + 1);
  for (var i = 0; i < s.length; i++) {
    units[i] = s.codeUnitAt(i);
  }
  units[s.length] = 0;
  return p;
}

Pointer<Char> _key(String s, Arena arena) => s.toNativeUtf8(allocator: arena).cast();

/// A UTF-16 string PDFium returns: [read] asked once for the length, then for the text.
String? _readWide(int Function(Pointer<UnsignedShort> buffer, int length) read, Arena arena) {
  final bytes = read(nullptr, 0);
  if (bytes <= 2) return null;
  final buffer = arena<UnsignedShort>(bytes ~/ 2);
  read(buffer, bytes);
  return String.fromCharCodes(buffer.cast<Uint16>().asTypedList(bytes ~/ 2 - 1));
}

String? annotString(PDFium pdfium, FPDF_ANNOTATION annot, String key, Arena arena) =>
    _readWide((b, n) => pdfium.FPDFAnnot_GetStringValue(annot, _key(key, arena), b, n), arena);

String? _appearance(PDFium pdfium, FPDF_ANNOTATION annot, Arena arena) =>
    _readWide((b, n) => pdfium.FPDFAnnot_GetAP(annot, FPDF_ANNOT_APPEARANCEMODE_NORMAL, b, n), arena);

/// The app's stroke in [annot], or null (another kind of annotation, another app's ink).
PdfInk? readInk(PDFium pdfium, FPDF_ANNOTATION annot, PdfPageBox box, Arena arena) {
  if (pdfium.FPDFAnnot_GetSubtype(annot) != FPDF_ANNOT_INK) return null;
  final id = annotString(pdfium, annot, 'NM', arena);
  if (id == null || !id.startsWith(PdfInk.idPrefix)) return null;
  final content = _appearance(pdfium, annot, arena);
  final stroke = content == null ? null : strokeFromAppearance(content, box);
  if (content == null || stroke == null) return null;
  // The color as drawn is the stream's fill (PDFium's `FPDFAnnot_GetColor` refuses an
  // annotation with an appearance); the opacity is the annotation's `/CA`.
  final ca = arena<Float>();
  final opacity = pdfium.FPDFAnnot_GetNumberValue(annot, _key('CA', arena), ca) != 0 ? ca.value : 1.0;
  return PdfInk(
    id,
    stroke,
    argb: fillOfAppearance(content) ?? 0xFF000000,
    opacity: opacity.isFinite ? opacity.clamp(0, 1) : 1,
  );
}

/// The fill color ([inkAppearance]'s `r g b rg` line) of an appearance stream, opaque.
int? fillOfAppearance(String content) {
  for (final line in content.split('\n')) {
    if (line.startsWith('%') || !line.endsWith(' rg')) continue;
    final parts = line.split(' ');
    if (parts.length != 4) return null;
    final rgb = [for (final p in parts.take(3)) double.tryParse(p)];
    if (rgb.any((v) => v == null || !v.isFinite)) return null;
    int byte(double? v) => (v!.clamp(0.0, 1.0) * 255).round();
    return 0xFF000000 | byte(rgb[0]) << 16 | byte(rgb[1]) << 8 | byte(rgb[2]);
  }
  return null;
}

/// The app's strokes on [page], in its annotations' order.
List<PdfInk> readPageInk(PDFium pdfium, FPDF_PAGE page, PdfPageBox box) => using((arena) {
  final out = <PdfInk>[];
  final count = pdfium.FPDFPage_GetAnnotCount(page);
  for (var i = 0; i < count; i++) {
    final annot = pdfium.FPDFPage_GetAnnot(page, i);
    if (annot == nullptr) continue;
    try {
      if (readInk(pdfium, annot, box, arena) case final ink?) out.add(ink);
    } finally {
      pdfium.FPDFPage_CloseAnnot(annot);
    }
  }
  return out;
});

/// Hides the app's strokes on [page] (in memory: a document drawn, never saved): the app
/// draws them itself. How many it hid.
int hideOwnInk(PDFium pdfium, FPDF_PAGE page) => using((arena) {
  var hidden = 0;
  final count = pdfium.FPDFPage_GetAnnotCount(page);
  for (var i = 0; i < count; i++) {
    final annot = pdfium.FPDFPage_GetAnnot(page, i);
    if (annot == nullptr) continue;
    try {
      if (pdfium.FPDFAnnot_GetSubtype(annot) != FPDF_ANNOT_INK) continue;
      final id = annotString(pdfium, annot, 'NM', arena);
      if (id == null || !id.startsWith(PdfInk.idPrefix)) continue;
      final content = _appearance(pdfium, annot, arena);
      if (content == null || !content.startsWith(_head)) continue;
      pdfium.FPDFAnnot_SetFlags(annot, pdfium.FPDFAnnot_GetFlags(annot) | FPDF_ANNOT_FLAG_HIDDEN);
      hidden++;
    } finally {
      pdfium.FPDFPage_CloseAnnot(annot);
    }
  }
  return hidden;
});

/// Removes the annotations named [ids] from [page]; how many went.
int removeInk(PDFium pdfium, FPDF_PAGE page, Set<String> ids) => using((arena) {
  if (ids.isEmpty) return 0;
  var removed = 0;
  for (var i = pdfium.FPDFPage_GetAnnotCount(page) - 1; i >= 0; i--) {
    final annot = pdfium.FPDFPage_GetAnnot(page, i);
    if (annot == nullptr) continue;
    final String? id;
    try {
      id = annotString(pdfium, annot, 'NM', arena);
    } finally {
      pdfium.FPDFPage_CloseAnnot(annot);
    }
    if (id != null && ids.contains(id) && pdfium.FPDFPage_RemoveAnnot(page, i) != 0) removed++;
  }
  return removed;
});

/// `D:YYYYMMDDHHmmSSZ`, [time] in UTC.
String pdfDate(DateTime time) {
  final t = time.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'D:${t.year.toString().padLeft(4, '0')}${two(t.month)}${two(t.day)}${two(t.hour)}${two(t.minute)}'
      '${two(t.second)}Z';
}

/// [ink] as a new ink annotation on [page] (docs/formats/PDF.md); false when PDFium refused.
bool addInk(PDFium pdfium, FPDF_PAGE page, PdfPageBox box, PdfInk ink, {DateTime? time}) => using((arena) {
  final s = ink.stroke;
  final bounds = InkGeometry.outlineOf(s.tool, s.width, s.points).bounds;
  if (bounds == null) return false;
  final annot = pdfium.FPDFPage_CreateAnnot(page, FPDF_ANNOT_INK);
  if (annot == nullptr) return false;
  var ok = false;
  try {
    // The rectangle in user space: the outline's corners mapped (a turned page swaps them).
    final (x0, y0) = box.toPdf(bounds.left - 1, bounds.top - 1);
    final (x1, y1) = box.toPdf(bounds.right + 1, bounds.bottom + 1);
    final rect = arena<FS_RECTF>();
    rect.ref
      ..left = x0 < x1 ? x0 : x1
      ..right = x0 < x1 ? x1 : x0
      ..bottom = y0 < y1 ? y0 : y1
      ..top = y0 < y1 ? y1 : y0;
    final line = InkGeometry.simplify(s.points, 0.25), n = line.length ~/ 3;
    final points = arena<FS_POINTF>(n);
    for (var i = 0; i < n; i++) {
      final (x, y) = box.toPdf(line[3 * i], line[3 * i + 1]);
      points[i]
        ..x = x
        ..y = y;
    }
    final c = ink.argb, alpha = (ink.opacity.clamp(0.0, 1.0) * 255).round();
    const color = FPDFANNOT_COLORTYPE.FPDFANNOT_COLORTYPE_Color;
    ok =
        pdfium.FPDFAnnot_SetRect(annot, rect) != 0 &&
        pdfium.FPDFAnnot_AddInkStroke(annot, points, n) >= 0 &&
        pdfium.FPDFAnnot_SetColor(annot, color, (c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff, alpha) != 0 &&
        pdfium.FPDFAnnot_SetBorder(annot, 0, 0, s.width) != 0 &&
        pdfium.FPDFAnnot_SetFlags(annot, FPDF_ANNOT_FLAG_PRINT) != 0 &&
        pdfium.FPDFAnnot_SetStringValue(annot, _key('NM', arena), _wide(ink.id, arena)) != 0 &&
        pdfium.FPDFAnnot_SetStringValue(
              annot,
              _key('M', arena),
              _wide(pdfDate(time ?? DateTime.now()), arena),
            ) !=
            0 &&
        pdfium.FPDFAnnot_SetAP(
              annot,
              FPDF_ANNOT_APPEARANCEMODE_NORMAL,
              _wide(inkAppearance(ink, box), arena),
            ) !=
            0;
  } finally {
    pdfium.FPDFPage_CloseAnnot(annot);
  }
  // Not half an annotation: the last one is the one just made.
  if (!ok) pdfium.FPDFPage_RemoveAnnot(page, pdfium.FPDFPage_GetAnnotCount(page) - 1);
  return ok;
});
