import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:vault/vault.dart';

import '../../services/services.dart';
import '../cards/canvas_card.dart' show canvasFileBytesProvider;

// A PDF's pages under a paper canvas (CANVAS.md §4 "A PDF's pages"): the PDF opened once per
// canvas in the PDFium worker, each page drawn at a size that follows the zoom.

/// A PDF open in the app's PDFium worker.
typedef PaperPdf = ({PdfWorker worker, OpenPdf pdf});

/// The PDF at a vault path, open while a page shows it; null when it isn't in the vault or
/// can't be read.
final paperPdfProvider = FutureProvider.autoDispose.family<PaperPdf?, VaultPath>((ref, path) async {
  final bytes = await ref.watch(canvasFileBytesProvider(path).future);
  if (bytes == null) return null;
  final worker = await ref.watch(pdfWorkerProvider.future);
  final pdf = await worker.open(bytes);
  if (pdf == null) return null;
  ref.onDispose(() => unawaited(worker.close(pdf).catchError((Object _) {})));
  return (worker: worker, pdf: pdf);
}, retry: (_, _) => null);

/// How many pixels a page point gets at [scale] (the board's zoom) on a screen of [ratio]:
/// a power of two, at least a quarter, so a zoom draws again only past a doubling.
double pdfPixelsPerPoint(double scale, double ratio) {
  final wanted = math.max(scale * ratio, 1 / 4);
  return math.pow(2, (math.log(wanted) / math.ln2).ceil()).toDouble();
}

/// The longest side a page is drawn at, in pixels: sharp at a page's width on a tablet, a
/// little soft past it.
const pdfMaxPixels = 2048;

/// Page [index] of the PDF at [path] on a page of the canvas (fitted inside, centred), drawn
/// [pixelsPerPoint] sharp. Blank while it loads, past the PDF's last page, or when the PDF
/// can't be read; a new sharpness keeps the old picture until the new one is drawn.
class PaperPdfPage extends ConsumerStatefulWidget {
  const PaperPdfPage({super.key, required this.path, required this.index, required this.pixelsPerPoint});

  final VaultPath path;
  final int index;
  final double pixelsPerPoint;

  @override
  ConsumerState<PaperPdfPage> createState() => _PaperPdfPageState();
}

class _PaperPdfPageState extends ConsumerState<PaperPdfPage> {
  ui.Image? _image;
  (PaperPdf, double)? _drawn;
  int _ticket = 0;

  @override
  void dispose() {
    _ticket++;
    _image?.dispose();
    super.dispose();
  }

  Future<void> _draw(PaperPdf open, double w, double h) async {
    final ticket = ++_ticket;
    final ppp = math.min(widget.pixelsPerPoint, pdfMaxPixels / math.max(math.max(w, h), 1));
    final pw = math.max(1, (w * ppp).round()), ph = math.max(1, (h * ppp).round());
    final Uint8List? pixels;
    try {
      pixels = await open.worker.render(open.pdf, widget.index, pw, ph);
    } on Object {
      return; // the worker stopped or the PDF closed: nothing to show
    }
    if (pixels == null || !mounted || ticket != _ticket) return;
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(pixels, pw, ph, ui.PixelFormat.bgra8888, done.complete);
    final image = await done.future;
    if (!mounted || ticket != _ticket) return image.dispose();
    final old = _image;
    setState(() => _image = image);
    old?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(paperPdfProvider(widget.path)).value;
    if (open == null || widget.index >= open.pdf.pageCount) return const SizedBox.expand();
    final (w, h) = open.pdf.size(widget.index);
    if (w <= 0 || h <= 0) return const SizedBox.expand();
    final want = (open, widget.pixelsPerPoint);
    if (_drawn != want) {
      _drawn = want;
      unawaited(_draw(open, w, h));
    }
    return FittedBox(
      key: const Key('paper-pdf'),
      child: SizedBox(
        width: w,
        height: h,
        child: _image == null
            ? const ColoredBox(color: Color(0xffffffff))
            : RawImage(image: _image, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
      ),
    );
  }
}
