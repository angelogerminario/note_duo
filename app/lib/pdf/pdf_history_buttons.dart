import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/undo_buttons.dart';
import 'pdf_document_provider.dart';

/// Undo and Redo in a PDF page's header, for the open PDF at [path]; there once something was
/// written on it.
class PdfHistoryButtons extends ConsumerWidget {
  const PdfHistoryButtons({super.key, required this.path});

  final VaultPath path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final document = ref.watch(pdfDocumentProvider(path)).value;
    if (document == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: document,
      builder: (context, _) => document.canUndo || document.canRedo
          ? UndoButtons(
              id: 'pdf',
              undo: document.canUndo ? document.undo : null,
              redo: document.canRedo ? document.redo : null,
            )
          : const SizedBox.shrink(),
    );
  }
}
