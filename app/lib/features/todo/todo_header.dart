import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'todo_page.dart';

/// The To-do screen's top with room: the shell's button at the window's edge, and the title over its
/// list, on the to-dos' own edge, the [actions] ending where they do. In the band's row, or under it
/// where the list starts too near the band's buttons.
class TodoHeader extends StatelessWidget {
  const TodoHeader({super.key, required this.title, required this.from, required this.actions});

  final String title;

  /// Where the to-dos' page starts (after the lists' column).
  final double from;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final tokens = context.tokens, room = CaptionRoom.maybeOf(context);
      final side = TodoPage.sideOf(context, box.maxWidth - from);
      final start = from + side + tokens.padding, end = side + tokens.padding;
      final button = ScreenChrome.maybeOf(context)?.leading == null ? 0.0 : 44 * tokens.scaling;
      final beside =
          start >= math.max(tokens.gap, room?.leading ?? 0) + button + tokens.gap &&
          end >= (room?.trailing ?? 0);
      final row = Padding(
        // The last button's icon ends with the field under it, not its empty edge.
        padding: EdgeInsetsDirectional.fromSTEB(
          start,
          beside ? tokens.gap : 0,
          math.max(0, end - tokens.gap),
          tokens.gap,
        ),
        child: Row(
          spacing: tokens.gap,
          children: [
            Expanded(
              child: KeyedSubtree(
                key: const Key('screen-title'),
                child: Text(
                  title,
                  style: ScreenHeader.titleStyle(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            ...actions,
          ],
        ),
      );
      const band = ScreenHeader(title: '');
      return beside
          ? Stack(
              // The button on the title's line, though that is the taller.
              alignment: Alignment.center,
              children: [
                band,
                SafeArea(bottom: false, child: row),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [band, row]);
    },
  );
}
