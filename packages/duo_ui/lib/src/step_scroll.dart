import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// A row that always stops with an item in its place: let go, it goes on as the platform's lists do, to the
/// nearest multiple of [step] points.
class StepScrollPhysics extends ScrollPhysics {
  const StepScrollPhysics(this.step, {super.parent});

  final double step;

  @override
  StepScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      StepScrollPhysics(step, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    final free = super.createBallisticSimulation(position, velocity);
    // Pulled past an end it comes back by itself, onto the first or the last.
    if (position.outOfRange) return free;
    final end = free?.x(double.infinity) ?? position.pixels;
    final to = ((end / step).round() * step).clamp(position.minScrollExtent, position.maxScrollExtent);
    final tolerance = toleranceFor(position), way = to - position.pixels;
    if (way.abs() < tolerance.distance) return null;
    // Slow, or thrown the other way than the nearest one: a spring there.
    if (velocity.abs() < 100 || velocity.sign != way.sign) {
      return ScrollSpringSimulation(spring, position.pixels, to, velocity, tolerance: tolerance);
    }
    return FrictionSimulation.through(position.pixels, to, velocity, tolerance.velocity * velocity.sign);
  }

  @override
  bool get allowImplicitScrolling => false;
}
