import 'package:flutter/widgets.dart';

import 'design.dart';

/// Undo and Redo in a page's top bar on a computer (a canvas, a PDF), off when there is nothing to do.
/// Keys: `<id>-undo`, `<id>-redo`.
class UndoButtons extends StatelessWidget {
  const UndoButtons({super.key, required this.id, required this.undo, required this.redo});

  final String id;
  final VoidCallback? undo, redo;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ChromeButton(key: Key('$id-undo'), icon: AppIcons.undo, semanticsLabel: 'Undo', onPress: undo),
      ChromeButton(key: Key('$id-redo'), icon: AppIcons.redo, semanticsLabel: 'Redo', onPress: redo),
    ],
  );
}
