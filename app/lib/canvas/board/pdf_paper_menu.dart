import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../document/canvas_document.dart';

/// The ⚙ menu's group on a PDF's pages: Open PDF (the PDF itself, in a tab, to write on it
/// there: docs/formats/PDF.md). In place of Paper and Paper Color, which a PDF's pages don't
/// have. Canvases an earlier version made with Write on It keep showing their PDF's pages
/// (internal 679).
FItemGroup pdfPaperMenu(
  BuildContext context, {
  required CanvasDocument document,
  required ValueChanged<VaultPath>? open,
}) {
  final pdf = VaultPath.tryParse(document.doc?.paper?.pdf ?? '');
  return FItemGroup(
    children: [
      if (open != null && pdf != null)
        MenuAction(
          key: const Key('canvas-pdf-open'),
          title: 'Open PDF',
          icon: AppIcons.pdf,
          onPress: () => open(pdf),
        ),
    ],
  );
}
