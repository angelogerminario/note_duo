import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'sidebar_reveal.dart';

/// A phone page's left edge (internal 1179): a swipe rightwards from the edge goes back, as ‹
/// does (Home is the sidebar's page: no drawer there on a phone). The page follows the finger
/// over the one it goes back to, as iOS's screens do ([PageSwipe] of the page's [PagePush],
/// internal 1221). A drag the other way and a tap go through to the page. In a [Stack]: the
/// edge's strip.
class BackEdge extends StatelessWidget {
  const BackEdge({super.key, required this.swipe});

  final PageSwipe swipe;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    top: 0,
    bottom: 0,
    width: context.tokens.metrics.pageEdgeSwipeWidth,
    child: RawGestureDetector(
      key: const Key('back-edge'),
      behavior: HitTestBehavior.translucent,
      gestures: {
        EdgeDragRecognizer: GestureRecognizerFactoryWithHandlers<EdgeDragRecognizer>(
          () => EdgeDragRecognizer(debugOwner: this),
          (drag) => drag
            ..sign = 1
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = ((_) => swipe.start())
            ..onUpdate = ((d) => swipe.update(d.primaryDelta ?? d.delta.dx))
            ..onEnd = ((d) => swipe.end(d.primaryVelocity ?? 0))
            ..onCancel = swipe.cancel,
        ),
      },
    ),
  );
}
