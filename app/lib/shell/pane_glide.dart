import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';

/// A side's page with room for tabs: one opened glides in from the right, one closed or gone back from
/// gives way to the page from the left, as the app's screens do (internal 1909). Between open tabs it
/// changes at once. The tabs and the page's bar stay still.
class PaneGlide extends StatefulWidget {
  const PaneGlide({super.key, required this.workspace, required this.tab, required this.child});

  final Workspace workspace;

  /// The side's open tab, whose page [child] is.
  final WorkspaceTab tab;
  final Widget child;

  @override
  State<PaneGlide> createState() => _PaneGlideState();
}

class _PaneGlideState extends State<PaneGlide> {
  int? _side;

  @override
  void didUpdateWidget(PaneGlide old) {
    super.didUpdateWidget(old);
    if (old.tab.current.id != widget.tab.current.id) _side = _sideFrom(old);
  }

  /// Which side the page shown now comes from, after [old]'s.
  int? _sideFrom(PaneGlide old) {
    final tab = widget.tab, was = old.tab;
    if (tab.id == was.id) {
      if (tab.destination is HomeDestination) return -1;
      return tab.lastStepWasBack && was.destination is! HomeDestination ? -1 : 1;
    }
    bool open(Workspace workspace, int id) => workspace.allTabs.any((t) => t.id == id);
    if (!open(widget.workspace, was.id)) return -1;
    return open(old.workspace, tab.id) ? null : 1;
  }

  /// A page moved to the other side is drawn there: its key can't be here too.
  bool _keeps(Object id) => widget.workspace.panes.every((p) => p.activeTab.current.id != id);

  @override
  Widget build(BuildContext context) => PageGlide(
    id: widget.tab.current.id,
    side: _side,
    // Home has no bar over it.
    top: widget.tab.destination is HomeDestination ? 0 : context.tokens.metrics.headerHeight + 1,
    keeps: _keeps,
    child: widget.child,
  );
}
