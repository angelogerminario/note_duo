import 'package:flutter/widgets.dart';

import 'side_column_controller.dart';

/// What a side column holds, its tickers off once the column has folded away (kept through the
/// slide): a panel that asks for them ([TickerMode]) builds nothing while nobody sees it, as under
/// a phone's page (`SidebarReveal` stops a covered drawer's).
class FoldedPanel extends StatelessWidget {
  const FoldedPanel({super.key, required this.column, required this.child});

  final SideColumnController column;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: column,
    builder: (context, child) => TickerMode(enabled: !column.collapsed || column.value > 0, child: child!),
    child: child,
  );
}
