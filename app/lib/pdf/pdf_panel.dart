import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf_ink/pdf_ink.dart' show PdfContentsLine;
import 'package:vault/vault.dart';

import '../design/design.dart';
import 'pdf_document.dart';
import 'pdf_document_provider.dart';
import 'pdf_reader.dart';
import 'pdf_strip.dart';

/// A PDF's contents or its small pages, in the side panel and a phone's sheet (`openPdfPages`).
/// [onPicked] follows a page picked (a phone shows it).
class PdfPanel extends ConsumerWidget {
  const PdfPanel({
    super.key,
    required this.path,
    required this.reader,
    required this.contents,
    this.large = false,
    this.onPicked,
  });

  final VaultPath path;
  final PdfReader reader;

  /// The contents, else the small pages.
  final bool contents;

  /// A phone's: larger numbers.
  final bool large;
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final document = ref.watch(pdfDocumentProvider(path)).value;
    if (document == null) return const SizedBox.shrink();
    return KeyedSubtree(
      key: const Key('pdf-panel'),
      child: contents
          ? _Contents(document: document, reader: reader, onPicked: onPicked)
          : PdfPages(
              document: document,
              reader: reader,
              columns: 2,
              large: large,
              end: sideListEnd(context, context.tokens.padding),
              onPicked: onPicked,
            ),
    );
  }
}

/// The place in [lines] of the chapter [page] is in: the last one that starts on it or before;
/// null before the first.
int? chapterAt(List<PdfContentsLine> lines, int page) {
  int? at;
  for (final (i, line) in lines.indexed) {
    if (line.page case final p? when p <= page && (at == null || p >= lines[at].page!)) at = i;
  }
  return at;
}

class _Contents extends ConsumerWidget {
  const _Contents({required this.document, required this.reader, this.onPicked});

  final PdfDocument document;
  final PdfReader reader;
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contents = ref.watch(pdfContentsProvider(document.path));
    final lines = contents.value;
    if (lines == null) return const SizedBox.shrink();
    if (lines.isEmpty) return Text('This PDF has no contents', style: context.text.mutedSm);
    final tokens = context.tokens, colors = context.theme.colors;
    return ListenableBuilder(
      listenable: reader,
      builder: (context, _) {
        final current = chapterAt(lines, reader.page);
        return ListView.builder(
          padding: EdgeInsets.only(bottom: sideListEnd(context, tokens.padding)),
          itemCount: lines.length,
          itemBuilder: (context, i) {
            final line = lines[i], page = line.page;
            final color = i == current ? colors.primary : null;
            return FButton(
              key: ValueKey('pdf-chapter-$i'),
              variant: i == current ? .secondary : .ghost,
              size: .sm,
              mainAxisAlignment: .start,
              onPress: page == null
                  ? null
                  : () {
                      reader.go(page, top: line.top);
                      onPicked?.call();
                    },
              child: Expanded(
                child: Row(
                  spacing: tokens.gap,
                  children: [
                    if (line.depth > 0) SizedBox(width: 12 * tokens.scaling * line.depth.clamp(0, 5)),
                    Expanded(
                      child: Text(
                        line.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          height: 1.4,
                          color: color,
                          fontWeight: line.depth == 0 ? FontWeight.w500 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (page != null) Text('${page + 1}', style: context.text.mutedXs.copyWith(color: color)),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
