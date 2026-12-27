import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../services/services.dart';
import '../workspace/workspace.dart' show BoardPlace, PageFind, PageMenu, PageNote;
import 'pdf_board.dart';
import 'pdf_document.dart';
import 'pdf_document_provider.dart';
import 'pdf_passwords.dart';
import 'pdf_reader.dart';
import 'pdf_strip.dart';

/// A PDF on its own page, to read and write on (docs/formats/PDF.md): its pages one under the
/// other on a white sheet each (whatever the app's appearance), drawn by PDFium as sharp as
/// the zoom needs; the app's strokes over them, saved into the PDF as ink annotations.
class PdfView extends ConsumerWidget {
  const PdfView({
    super.key,
    required this.path,
    this.note,
    this.menu,
    this.reader,
    this.find,
    this.place,
    this.onPlace,
    this.strip = true,
    this.bare,
    this.onShare,
  });

  final VaultPath path;

  /// The words by the page's name: a phone's page in view.
  final PageNote? note;

  /// The page's additions to a phone's ⋯ menu.
  final PageMenu? menu;

  /// The page shown and asked for, shared with the side panel; with one, a wide view has the
  /// small pages over the desk at its right.
  final PdfReader? reader;

  /// Find in this page.
  final PageFind? find;

  /// Where its tab left it, and told where it is left (null: the page it was last read at).
  final BoardPlace? place;
  final ValueChanged<BoardPlace>? onPlace;

  /// Whether the small pages may show (not beside the side panel).
  final bool strip;

  /// A phone's: the pages alone (a tap on them), and the file shared.
  final ValueNotifier<bool>? bare;
  final ValueChanged<Rect>? onShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opening = ref.watch(pdfDocumentProvider(path));
    return switch (opening) {
      AsyncError(error: PdfCantOpen(problem: PdfProblem.password, :final tried), :final isLoading) =>
        SafeArea(
          child: PdfLockedCard(path: path, wrong: tried, opening: isLoading),
        ),
      AsyncData(value: final document?) => _open(context, ref, document),
      AsyncError(:final error) => _cantShow(error is PdfCantOpen ? '$error' : describeFileError(error)),
      _ => const Center(child: FCircularProgress(key: Key('pdf-loading'))),
    };
  }

  Widget _open(BuildContext context, WidgetRef ref, PdfDocument document) {
    final reader = this.reader;
    // Told as it goes away too: no `ref` then.
    final choices = ref.read(devicePreferencesProvider.notifier);
    final key = '${ref.read(openVaultProvider).value?.record.id}/${path.value}';
    final board = PdfBoard(
      key: ObjectKey(document),
      document: document,
      note: note,
      menu: menu,
      reader: reader,
      find: find,
      place: place,
      onPlace: onPlace,
      bare: bare,
      onShare: onShare,
      page: ref.read(pdfPagesPreference.provider)[key] ?? 0,
      onPage: (page) => unawaited(
        choices.change(
          (p) => p.withValue(pdfPagesPreference, withPdfPage(p.get(pdfPagesPreference), key, page)),
        ),
      ),
    );
    // Read once it is open: the side panel's and the phone's menu's.
    ref.watch(pdfContentsProvider(path));
    if (reader == null) return board;
    final strip = this.strip && document.pageCount > 1;
    return Stack(
      fit: StackFit.expand,
      children: [
        board,
        if (PhoneToolbarPlace.of(context) == null)
          PdfStrip(document: document, reader: reader, find: find, shown: strip),
      ],
    );
  }
}

Widget _cantShow(String message) => SafeArea(
  child: PageMessage(
    key: const Key('file-cant-show'),
    picture: const CatPicture(CatEyes.crossed),
    title: 'Can’t open this PDF',
    message: message,
  ),
);
