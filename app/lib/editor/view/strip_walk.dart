import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The strip's buttons from the keyboard: ⌥F10 lights the first, the arrows go on, Return or Space
/// presses it, Escape or any other key ends it. The editor keeps the focus all along and hands its keys
/// here ([key]), so the toolbar never takes it.
class StripWalk extends ChangeNotifier {
  final _stops = <_WalkStopState>{};
  _WalkStopState? _at;

  bool get isOn => _at != null;

  static const _start = SingleActivator(LogicalKeyboardKey.f10, alt: true);

  /// The buttons that can be pressed, as they lie.
  List<_WalkStopState> get _inOrder {
    double left(_WalkStopState stop) =>
        (stop.context.findRenderObject()! as RenderBox).localToGlobal(Offset.zero).dx;
    final rtl = _stops.isNotEmpty && Directionality.of(_stops.first.context) == TextDirection.rtl;
    return [
      for (final stop in _stops)
        if (stop.widget.onPress != null) stop,
    ]..sort((a, b) => rtl ? left(b).compareTo(left(a)) : left(a).compareTo(left(b)));
  }

  /// Whether [event] was the walk's.
  bool key(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    if (_start.accepts(event, HardwareKeyboard.instance)) {
      _to(isOn ? null : _inOrder.firstOrNull);
      return _stops.isNotEmpty;
    }
    if (!isOn) return false;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
        _step(1);
      case LogicalKeyboardKey.arrowLeft:
        _step(-1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.space:
        final stop = _at;
        end();
        stop?.widget.onPress?.call(stop.context);
      case LogicalKeyboardKey.escape:
        end();
      case _ when _modifiers.contains(event.logicalKey):
        return false;
      case _:
        end();
        return false;
    }
    return true;
  }

  static final _modifiers = {
    for (final key in [
      LogicalKeyboardKey.shift,
      LogicalKeyboardKey.alt,
      LogicalKeyboardKey.meta,
      LogicalKeyboardKey.control,
    ]) ...[
      key,
      ...key.synonyms,
      ...LogicalKeyboardKey.expandSynonyms({key}),
    ],
  };

  void _step(int by) {
    final stops = _inOrder;
    if (stops.isEmpty) return end();
    final next = stops.indexOf(_at!) + by;
    _to(stops[next % stops.length]);
  }

  void end() => _to(null);

  void _to(_WalkStopState? stop) {
    if (stop == _at) return;
    _at = stop;
    notifyListeners();
  }

  void _gone(_WalkStopState stop) {
    _stops.remove(stop);
    if (stop == _at) _at = null; // its ring goes with it
  }
}

/// One of the walk's buttons: what [builder] makes, ringed while the walk is at it.
class WalkStop extends StatefulWidget {
  const WalkStop({super.key, required this.walk, required this.onPress, required this.builder});

  final StripWalk walk;
  final void Function(BuildContext context)? onPress;
  final Widget Function(BuildContext context, {required bool ringed}) builder;

  @override
  State<WalkStop> createState() => _WalkStopState();
}

class _WalkStopState extends State<WalkStop> {
  var _ringed = false;

  @override
  void initState() {
    super.initState();
    widget.walk
      .._stops.add(this)
      ..addListener(_changed);
  }

  @override
  void dispose() {
    widget.walk
      ..removeListener(_changed)
      .._gone(this);
    super.dispose();
  }

  void _changed() {
    final ringed = widget.walk._at == this;
    if (ringed != _ringed) setState(() => _ringed = ringed);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, ringed: _ringed);
}
