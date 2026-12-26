import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// "Later": a setting or a choice still to come, shown so the screen has its final shape (a
/// disabled row looks like an enabled one, so it says so).
class LaterBadge extends StatelessWidget {
  const LaterBadge({super.key});

  @override
  Widget build(BuildContext context) => FBadge(variant: .secondary, child: const Text('Later'));
}

/// A vault only read (a folder picked in Files): an outline badge.
class ReadOnlyBadge extends StatelessWidget {
  const ReadOnlyBadge({super.key});

  @override
  Widget build(BuildContext context) => FBadge(variant: .outline, child: const Text('Read-only'));
}

/// Something that failed, in words: forui's destructive alert with the alert icon.
class ErrorAlert extends StatelessWidget {
  const ErrorAlert({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => FAlert(
    variant: .destructive,
    icon: const Icon(FLucideIcons.circleAlert),
    title: Text(title),
    subtitle: Text(message),
  );
}

/// A small spinner in a button's leading slot or a row's trailing one while its action runs.
class ButtonSpinner extends StatelessWidget {
  const ButtonSpinner({super.key});

  @override
  Widget build(BuildContext context) => const FCircularProgress(size: .sm);
}
