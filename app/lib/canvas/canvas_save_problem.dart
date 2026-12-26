import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../design/save_problem_banner.dart';
import '../surface/toolbar_edge.dart';
import 'board/canvas_toolbar_dock.dart';
import 'document/canvas_document.dart';
import 'recording/canvas_recordings.dart';

/// The canvas's [SaveProblemBanner], at the top of the board, under what is there: the toolbar or
/// the recording's bar.
class CanvasSaveProblem extends ConsumerWidget {
  const CanvasSaveProblem({super.key, required this.document, required this.recordings});

  final CanvasDocument document;
  final CanvasRecordings? recordings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final edge = CanvasToolbarDock.phoneEdge(context) ?? ref.watch(ToolbarEdge.preference.provider);
    final top = MediaQuery.paddingOf(context).top + 12;
    final banner = SaveProblemBanner(document: document, what: 'this canvas');
    return ListenableBuilder(
      listenable: Listenable.merge([recordings]),
      builder: (context, banner) {
        final under = edge == ToolbarEdge.top || (recordings?.showsBar ?? false);
        return Padding(
          padding: EdgeInsets.fromLTRB(12, under ? top + ToolbarMetrics.height + 12 : top, 12, 0),
          child: banner,
        );
      },
      child: banner,
    );
  }
}
