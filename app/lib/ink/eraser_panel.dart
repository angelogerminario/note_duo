import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'ink_kinds.dart';
import 'ink_panel.dart';
import 'ink_tool.dart';
import 'ink_tools.dart';

/// The eraser's panel over the toolbar (CANVAS.md §3 "Eraser"), opened by a tap on the picked
/// eraser as the pen's is: the Eraser (only the ink it touches) and the Object Eraser (whole
/// strokes), the one in use lit, what it does under them.
class EraserPanel extends StatelessWidget {
  const EraserPanel({super.key, required this.tools});

  final InkTools tools;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: tools,
    builder: (context, _) => ToolbarPill(
      key: const Key('eraser-panel'),
      child: Padding(
        padding: const EdgeInsets.all(InkPanel.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final kind in EraserKind.values)
                  ToolbarButton(
                    key: Key('eraser-${kind.name}'),
                    icon: Icon(eraserIcon(kind)),
                    label: eraserName(kind),
                    lit: tools.eraser == kind,
                    onPress: () => tools.eraser = kind,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${eraserName(tools.eraser)}: ${eraserHint(tools.eraser).toLowerCase()}',
              key: const Key('eraser-hint'),
              style: context.text.mutedSm,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}
