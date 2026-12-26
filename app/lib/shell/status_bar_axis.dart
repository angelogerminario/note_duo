import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../platform/vertical_bar.dart';

/// Where the status bar stands (internal 1091): in a row at the top, the camera's band (the folded
/// iPhone Duo's column turned back), or beside the camera in the system's vertical bar: with room (the
/// unfolded Duo sideways, internal 1103) on every screen, on a phone for a [page] (a note open). Asks
/// [VerticalBar] as it changes, and for the row again when it goes and no other has taken its place.
class StatusBarAxis extends ConsumerStatefulWidget {
  const StatusBarAxis({super.key, this.page = false, required this.child});

  final bool page;
  final Widget child;

  @override
  ConsumerState<StatusBarAxis> createState() => _StatusBarAxisState();
}

class _StatusBarAxisState extends ConsumerState<StatusBarAxis> {
  late final _Axis _axis = ref.read(_axisProvider);

  void _ask() =>
      _axis.take(this, vertical: widget.page || !ShellMetrics.isCompact(MediaQuery.sizeOf(context).width));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ask();
  }

  @override
  void didUpdateWidget(StatusBarAxis old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _ask();
  }

  @override
  void dispose() {
    _axis.leave(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The one say on [VerticalBar]: the last [StatusBarAxis] to ask has it. As one screen replaces
/// another (a vault opened over another) the new one asks before the old one goes: the old one's
/// going then changes nothing (internal 1596).
class _Axis {
  _Axis(this._bar);

  final VerticalBar _bar;
  Object? _holder;
  var _vertical = false;

  void take(Object holder, {required bool vertical}) {
    _holder = holder;
    _set(vertical);
  }

  void leave(Object holder) {
    if (!identical(holder, _holder)) return;
    _holder = null;
    _set(false);
  }

  void _set(bool vertical) {
    if (vertical == _vertical) return;
    _vertical = vertical;
    _bar.allow(vertical);
  }
}

final _axisProvider = Provider<_Axis>((ref) => _Axis(ref.watch(verticalBarProvider)));
