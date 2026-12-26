import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stylet/stylet.dart';

/// What every board's ink input shares: the Pencil's native data (its 240 Hz samples, UIKit's
/// predicted ones, the double tap; null in widget tests, which have no platform plugins) and
/// whether a Pencil was used since the app started (CANVAS.md §3: from then on a finger pans).
class InkEnvironment {
  InkEnvironment({this.stylet});

  final Stylet? stylet;
  final pencilUsed = ValueNotifier(false);

  void dispose() => pencilUsed.dispose();
}

final inkEnvironmentProvider = Provider<InkEnvironment>((ref) {
  final environment = InkEnvironment(stylet: Stylet.instance);
  ref.onDispose(environment.dispose);
  return environment;
});
