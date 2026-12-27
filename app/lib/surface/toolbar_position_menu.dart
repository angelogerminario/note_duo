import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'toolbar_edge.dart';

/// Toolbar Position: the edges to pick from, [edge] checked. In a canvas's settings, and in a PDF's ⋯
/// on a phone.
FItemGroupMixin toolbarPositionMenu({required ToolbarEdge edge, required ValueChanged<ToolbarEdge> onEdge}) =>
    FItemGroup(
      children: [
        MenuSubmenu(
          key: const Key('canvas-toolbar-position'),
          title: 'Toolbar Position',
          icon: edge.icon,
          submenu: [
            FItemGroup(
              children: [
                for (final e in ToolbarEdge.values)
                  MenuAction(
                    key: Key('canvas-toolbar-${e.name}'),
                    title: e.label,
                    icon: e.icon,
                    checked: e == edge,
                    onPress: () => onEdge(e),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
