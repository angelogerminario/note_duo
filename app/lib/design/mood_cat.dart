import 'dart:async';
import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

import 'cat.dart';

/// What a vault's cat does: its eyes and a small badge at its cheek.
enum CatMood {
  /// No badge.
  calm(CatEyes.open),

  /// Looks left and right, arrows turning in the badge, for as long as it lasts; then it smiles over a
  /// tick for a moment.
  busy(CatEyes.aside),

  /// Asleep, a crossed-out Wi-Fi sign in the badge.
  asleep(CatEyes.shut),

  /// Its eyes crossed, a red badge with an exclamation mark.
  hurt(CatEyes.crossed);

  const CatMood(this.eyes);

  /// Its eyes when it holds still.
  final CatEyes eyes;
}

/// The cat [size] wide in its [color], doing what its [mood] says; its open eyes blink every few
/// seconds. With Reduce Motion it only changes its eyes and its badge.
class MoodCat extends StatefulWidget {
  const MoodCat({super.key, required this.size, required this.color, this.mood = CatMood.calm});

  final double size;
  final Color color;
  final CatMood mood;

  @override
  State<MoodCat> createState() => _MoodCatState();
}

class _MoodCatState extends State<MoodCat> with TickerProviderStateMixin {
  static const _look = Duration(milliseconds: 1800), _smile = Duration(milliseconds: 1800);

  /// 1 when nothing moves.
  late final _time = AnimationController(vsync: this, value: 1);
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  static final _chance = math.Random();
  Timer? _nextBlink;
  bool _smiles = false;
  CatMood? _did;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _act();
    _waitToBlink();
  }

  @override
  void didUpdateWidget(MoodCat old) {
    super.didUpdateWidget(old);
    _act();
    if (old.mood != widget.mood) _waitToBlink();
  }

  @override
  void dispose() {
    _nextBlink?.cancel();
    _blink.dispose();
    _time.dispose();
    super.dispose();
  }

  /// The next blink, 2 to 7 seconds from now; none while its eyes aren't open or nobody sees it.
  void _waitToBlink() {
    _nextBlink?.cancel();
    final open = widget.mood == CatMood.calm || widget.mood == CatMood.busy;
    if (!open || context.reduceMotion || !TickerMode.valuesOf(context).enabled) return;
    _nextBlink = Timer(Duration(milliseconds: 2000 + _chance.nextInt(5000)), () {
      _blink.forward(from: 0);
      _waitToBlink();
    });
  }

  void _act() {
    final mood = widget.mood, before = _did;
    if (context.reduceMotion) {
      _smiles = false;
      _did = mood;
      _time.value = 1;
      return;
    }
    if (mood == before) return;
    _did = mood;
    _smiles = mood == CatMood.calm && before == CatMood.busy;
    switch (mood) {
      case CatMood.busy:
        _time.repeat(period: _look);
      case CatMood.calm when _smiles:
        _run(_smile);
      case CatMood.asleep || CatMood.hurt when before != null:
        _run(Motion.move);
      case _:
        _time.value = 1;
    }
  }

  void _run(Duration duration) {
    _time
      ..duration = duration
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_time, _blink]),
        builder: (context, _) {
          final t = _time.value, moving = _time.isAnimating;
          final smiling = _smiles && moving;
          final _Badge? badge = switch (widget.mood) {
            CatMood.busy => _Badge.arrows,
            CatMood.asleep => _Badge.offline,
            CatMood.hurt => _Badge.mark,
            CatMood.calm => smiling ? _Badge.tick : null,
          };
          // How big the badge is: it grows in, and the tick goes again.
          final grown = switch (badge) {
            _Badge.tick => t < 0.85 ? Motion.ease.transform((t / 0.15).clamp(0, 1)) : (1 - t) / 0.15,
            _Badge.offline || _Badge.mark => Motion.ease.transform(t),
            _ => 1.0,
          };
          final looks = widget.mood == CatMood.busy && moving;
          final cat = Cat(
            size: widget.size,
            color: widget.color,
            eyes: smiling
                ? CatEyes.happy
                : looks
                ? CatEyes.open
                : widget.mood.eyes,
            look: looks ? _gaze(t) : 0,
            // Shut and open again.
            blink: _blink.isAnimating ? math.sin(_blink.value * math.pi) : 0,
          );
          if (badge == null) return cat;
          return CustomPaint(
            foregroundPainter: _BadgePainter(
              badge,
              grown: grown,
              turn: looks ? t : 0,
              fill: switch (badge) {
                _Badge.arrows => widget.color,
                _Badge.tick => context.tokens.named.green,
                _Badge.offline => colors.mutedForeground,
                _Badge.mark => colors.destructive,
              },
              ink: colors.background,
            ),
            child: ClipPath(clipper: _BadgeRoom(grown), child: cat),
          );
        },
      ),
    );
  }

  /// From -1 (left) to 1 (right) and back, resting a while at each.
  static double _gaze(double t) => (math.sin(t * math.pi * 2) * 1.8).clamp(-1.0, 1.0);
}

/// What the badge has in it.
enum _Badge { arrows, tick, offline, mark }

/// The badge's middle and radius, and the radius of the room round it, for a cat 1 wide.
const _middle = Offset(1, 0.83), _radius = 0.22, _room = 0.27;

/// The cat without the badge's room.
class _BadgeRoom extends CustomClipper<Path> {
  const _BadgeRoom(this.grown);

  final double grown;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect((Offset.zero & size).inflate(size.width))
    ..addOval(Rect.fromCircle(center: _middle * size.width, radius: _room * grown * size.width));

  @override
  bool shouldReclip(_BadgeRoom old) => old.grown != grown;
}

class _BadgePainter extends CustomPainter {
  const _BadgePainter(
    this.badge, {
    required this.grown,
    required this.turn,
    required this.fill,
    required this.ink,
  });

  final _Badge badge;
  final double grown;

  /// How far round the arrows are, in turns.
  final double turn;
  final Color fill, ink;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.27
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final at = _middle * size.width;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      // The badge is 1 from its middle to its edge.
      ..scale(_radius * size.width * grown)
      ..drawCircle(Offset.zero, 1, Paint()..color = fill);
    switch (badge) {
      case _Badge.arrows:
        canvas.rotate(turn * math.pi * 2);
        for (var i = 0; i < 2; i++) {
          canvas
            ..drawArc(
              Rect.fromCircle(center: Offset.zero, radius: 0.54),
              math.pi * 1.08,
              math.pi * 0.66,
              false,
              line..strokeWidth = 0.21,
            )
            ..drawPath(_head, Paint()..color = ink)
            ..rotate(math.pi);
        }
      case _Badge.tick:
        canvas.drawPath(_tick, line);
      case _Badge.offline:
        for (final radius in const [0.5, 0.96]) {
          canvas.drawArc(
            Rect.fromCircle(center: _dot, radius: radius),
            -math.pi * 0.75,
            math.pi / 2,
            false,
            line..strokeWidth = 0.19,
          );
        }
        canvas.drawCircle(_dot, 0.15, Paint()..color = ink);
        // The line across it, with room beside it.
        for (final (color, width) in [(fill, 0.4), (ink, 0.16)]) {
          canvas.drawLine(
            const Offset(-0.48, -0.62),
            const Offset(0.56, 0.5),
            line
              ..color = color
              ..strokeWidth = width,
          );
        }
      case _Badge.mark:
        canvas
          ..drawLine(const Offset(0, -0.5), const Offset(0, 0.06), line..strokeWidth = 0.29)
          ..drawCircle(const Offset(0, 0.5), 0.17, Paint()..color = ink);
    }
    canvas.restore();
  }

  /// The Wi-Fi sign's dot.
  static const _dot = Offset(-0.02, 0.5);

  /// The end of an arrow's arc.
  static final _head = Path()
    ..moveTo(0.66, -0.1)
    ..lineTo(0.6, -0.58)
    ..lineTo(0.18, -0.3)
    ..close();

  static final _tick = Path()
    ..moveTo(-0.44, 0.04)
    ..lineTo(-0.12, 0.36)
    ..lineTo(0.46, -0.34);

  @override
  bool shouldRepaint(_BadgePainter old) =>
      old.badge != badge || old.grown != grown || old.turn != turn || old.fill != fill || old.ink != ink;
}
