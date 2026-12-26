import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// A row's first line: its [title], and at the row's end the [folder], which gives way to a long title.
class TitleAndFolder extends StatelessWidget {
  const TitleAndFolder({super.key, required this.title, required this.folder});

  final Widget title;
  final String folder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => Row(
      spacing: context.tokens.gap,
      children: [
        Expanded(child: title),
        if (folder.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room.maxWidth * 0.4),
            child: Text(folder, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.mutedXs),
          ),
      ],
    ),
  );
}
