import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import 'pdf_document_provider.dart';
import 'pdf_page_field.dart';
import 'pdf_panel.dart';
import 'pdf_reader.dart';

/// A phone's Pages: a sheet with a PDF's contents and small pages, and a field for a page's number. A page
/// picked closes it.
Future<void> openPdfPages(BuildContext context, VaultPath path, PdfReader reader) => showAppSheet<void>(
  context: context,
  title: path.name,
  builder: (context) => PdfPagesSheet(path: path, reader: reader),
);

class PdfPagesSheet extends ConsumerStatefulWidget {
  const PdfPagesSheet({super.key, required this.path, required this.reader});

  final VaultPath path;
  final PdfReader reader;

  @override
  ConsumerState<PdfPagesSheet> createState() => _PdfPagesSheetState();
}

class _PdfPagesSheetState extends ConsumerState<PdfPagesSheet> {
  bool _contents = false;

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(pdfDocumentProvider(widget.path)).value?.pageCount ?? 0;
    final chapters = ref.watch(pdfContentsProvider(widget.path)).value?.isNotEmpty ?? false;
    final contents = _contents && chapters, pad = context.tokens.padding, gap = context.tokens.gap;
    void done() => Navigator.of(context).pop();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, gap / 2, pad, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            if (chapters)
              LayoutBuilder(
                builder: (context, box) => FitTabs(
                  width: box.maxWidth,
                  index: contents ? 0 : 1,
                  onChange: (i) => setState(() => _contents = i == 0),
                  labels: const [
                    (text: 'Contents', key: Key('pdf-sheet-contents')),
                    (text: 'Pages', key: Key('pdf-sheet-pages')),
                  ],
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PdfPageField(
                key: const Key('pdf-page-field'),
                reader: widget.reader,
                count: count,
                onPicked: done,
              ),
            ),
            Expanded(
              child: PdfPanel(
                path: widget.path,
                reader: widget.reader,
                contents: contents,
                large: true,
                onPicked: done,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
