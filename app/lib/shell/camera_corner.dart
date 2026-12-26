import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../platform/vertical_bar.dart';

/// The app's [TopBand] with the camera's corner and the room iOS gives a top bar beside it
/// ([VerticalBar.camera]: the folded Duo's, internal 1096 and 1273), followed as it changes.
class CameraCornerBand extends ConsumerStatefulWidget {
  const CameraCornerBand({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CameraCornerBand> createState() => _CameraCornerBandState();
}

class _CameraCornerBandState extends ConsumerState<CameraCornerBand> {
  CameraPlace _place = CameraPlace.none;
  late final StreamSubscription<CameraPlace> _places;

  @override
  void initState() {
    super.initState();
    _places = ref.read(verticalBarProvider).camera().listen((place) {
      if (mounted && place != _place) setState(() => _place = place);
    });
  }

  @override
  void dispose() {
    unawaited(_places.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    final corner = switch (_place.edge) {
      CameraEdge.none => CameraCorner.none,
      CameraEdge.leading => rtl ? CameraCorner.right : CameraCorner.left,
      CameraEdge.trailing => rtl ? CameraCorner.left : CameraCorner.right,
    };
    final size = MediaQuery.sizeOf(context);
    final bar = corner == CameraCorner.none ? null : _place.bar.deflateRect(Offset.zero & size);
    return TopBand(corner: corner, bar: bar, child: widget.child);
  }
}
