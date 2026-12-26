import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart' show PdfContentsLine;
import 'package:vault/vault.dart';

import '../design/design.dart' show outsideFrame;
import '../services/services.dart';
import 'pdf_document_provider.dart';

/// Where a PDF's page is read, shared by its view and what lists its pages beside it (the strip,
/// the side panel): the view says the page it shows ([show]), the others ask it to go to one
/// ([go], heard through [jumps]).
class PdfReader extends ChangeNotifier {
  int _page = 0, _jumps = 0;
  double _top = 0;
  bool _gone = false, _stripFits = false;

  /// The page in the middle of the view, from 0.
  int get page => _page;

  /// Counts the times the view was asked to go somewhere: to [page], [top] points down it.
  int get jumps => _jumps;
  double get top => _top;

  /// Whether the desk beside the page has room for the small pages, as the view says.
  bool get stripFits => _stripFits;

  set stripFits(bool fits) {
    if (fits == _stripFits) return;
    _stripFits = fits;
    _tell();
  }

  /// The view shows [page] now.
  void show(int page) {
    if (page == _page) return;
    _page = page;
    _tell();
  }

  /// Asks the view for [page], [top] points down it.
  void go(int page, {double top = 0}) {
    _page = page;
    _top = top;
    _jumps++;
    _tell();
  }

  void _tell() => outsideFrame(() {
    if (!_gone) notifyListeners();
  });

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The reader of a history entry's PDF (by its id), alive while something shows it.
final pdfReaderProvider = Provider.autoDispose.family<PdfReader, int>((ref, entryId) {
  final reader = PdfReader();
  ref.onDispose(reader.dispose);
  return reader;
});

/// The contents of the open PDF at a path (its bookmarks); empty when it has none.
final pdfContentsProvider = FutureProvider.autoDispose.family<List<PdfContentsLine>, VaultPath>((
  ref,
  path,
) async {
  final document = await ref.watch(pdfDocumentProvider(path).future);
  return await document?.source.contents() ?? const [];
}, retry: (_, _) => null);

/// The page each PDF was left on (a vault's id and the PDF's path → its page, from 0), the last
/// read last: a PDF opened again starts there. Those on their first page aren't kept.
const pdfPagesPreference = Preference<Map<String, int>>('pdf.pages', _pages, encode: _somePages);

const maxPdfPages = 200;

Map<String, int> _pages(Object? saved) => {
  if (Saved.map(saved) case final map?)
    for (final MapEntry(:key, :value) in map.entries)
      if (value is int && value > 0) key: value,
};

Object? _somePages(Map<String, int> pages) => pages.isEmpty ? null : pages;

/// [pages] with [key]'s now [page], the oldest past [maxPdfPages] dropped.
Map<String, int> withPdfPage(Map<String, int> pages, String key, int page) {
  final next = {...pages}..remove(key);
  if (page > 0) next[key] = page;
  return Map.fromEntries(next.entries.skip(next.length > maxPdfPages ? next.length - maxPdfPages : 0));
}
