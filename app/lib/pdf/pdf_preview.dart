import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart';

import '../services/services.dart';

/// A PDF's number of pages and its first page, small; no picture for one that can't be read (it is
/// locked or damaged), and no pages.
typedef PdfPreview = ({int pages, ui.Image? first});

/// The [PdfPreview] of the PDF at a path on this device (not in a vault), read on the PDF worker.
final pdfPreviewProvider = FutureProvider.autoDispose.family<PdfPreview, String>((ref, path) async {
  final worker = await ref.watch(pdfWorkerProvider.future);
  final pdf = await worker.openFile(path);
  if (pdf is! OpenPdf) return (pages: 0, first: null);
  try {
    final pages = pdf.sizes.length ~/ 2;
    if (pages == 0 || pdf.sizes[0] <= 0) return (pages: pages, first: null);
    final height = (_width * pdf.sizes[1] / pdf.sizes[0]).round().clamp(1, _width * 3);
    final pixels = await worker.render(pdf, 0, _width, height);
    if (pixels == null) return (pages: pages, first: null);
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(pixels, _width, height, ui.PixelFormat.bgra8888, done.complete);
    final first = await done.future;
    ref.onDispose(first.dispose);
    return (pages: pages, first: first);
  } finally {
    await worker.close(pdf);
  }
}, retry: (_, _) => null);

/// The first page's width in pixels.
const _width = 180;
