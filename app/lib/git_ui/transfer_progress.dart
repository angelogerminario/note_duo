import 'package:flutter/widgets.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import 'git_words.dart';

/// A bar filled to the share done; one running along while nobody knows it.
class ShareBar extends StatelessWidget {
  const ShareBar(this.fraction, {super.key});

  final double? fraction;

  @override
  Widget build(BuildContext context) => switch (fraction) {
    final share? => FDeterminateProgress(value: share),
    null => const FProgress(),
  };
}

/// A clone's progress: a bar, and what it is doing.
class CloneProgress extends StatelessWidget {
  const CloneProgress(this.progress, {super.key});

  final GitProgress progress;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('git-clone-progress'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: context.tokens.gap,
    children: [
      ShareBar(progress.fraction),
      Text(gitProgressLabel(progress), style: context.text.mutedSm),
    ],
  );
}
