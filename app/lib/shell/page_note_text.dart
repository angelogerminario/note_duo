import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';

/// [note]'s words, small and muted; nothing while it has none.
class PageNoteText extends StatelessWidget {
  const PageNoteText({super.key, required this.note, this.padding = EdgeInsets.zero, this.color});

  final PageNote note;

  /// Its words' colour; the theme's muted one without.
  final Color? color;

  /// Around the words, only while there are some.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: note,
    builder: (context, _) => switch (note.text) {
      final text? => Padding(
        padding: padding,
        child: Text(
          text,
          key: const Key('page-note'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.xs.copyWith(
            color: color ?? context.theme.colors.mutedForeground,
            fontFeatures: const [FontFeature.tabularFigures()],
            height: 1.2,
          ),
        ),
      ),
      null => const SizedBox.shrink(),
    },
  );
}
