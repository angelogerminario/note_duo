import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/undo_buttons.dart';
import 'document/canvas_document_provider.dart';

/// Undo and redo in a canvas page's header (CANVAS.md §2), for the open canvas at [path].
class CanvasHistoryButtons extends ConsumerWidget {
  const CanvasHistoryButtons({super.key, required this.path});

  final VaultPath path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final document = ref.watch(canvasDocumentProvider(path)).value;
    if (document == null || document.readOnly) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: document,
      builder: (context, _) => UndoButtons(
        id: 'canvas',
        undo: document.canUndo ? document.undo : null,
        redo: document.canRedo ? document.redo : null,
      ),
    );
  }
}
