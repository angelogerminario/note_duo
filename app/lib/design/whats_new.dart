import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// What was new in a version: its [lines] one under another, a dot before each, with this
/// system's keys (they are written with the Mac's).
class WhatsNewList extends StatelessWidget {
  const WhatsNewList(this.lines, {super.key});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, text = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 0.75,
      children: [
        for (final line in lines)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: gap,
            children: [
              ExcludeSemantics(child: Text('•', style: text.mutedSm)),
              Expanded(child: Text(keysInWords(line), style: text.sm)),
            ],
          ),
      ],
    );
  }
}
