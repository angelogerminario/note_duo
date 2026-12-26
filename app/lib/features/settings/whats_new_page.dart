import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart' show monthNames;

import '../../design/design.dart';
import '../../services/services.dart';

/// Settings › About › What's New: every version of the app, the newest first, each with its day and
/// what was new; this app's is marked. One the app has found but doesn't run yet stands above them.
class WhatsNewPage extends ConsumerWidget {
  const WhatsNewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownVersionProvider);
    final known = ref.watch(releaseNotesProvider).value ?? const <Release>[];
    final next = ref.watch(appUpdateProvider.select((u) => newsOf(u.report)));
    final releases = [
      if (next != null && !known.any((r) => compareVersions(r.version, next.version) >= 0)) next,
      ...known,
    ];
    final gap = context.tokens.gap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 2,
      children: [
        for (final (i, release) in releases.indexed) ...[
          if (i > 0) const Rule(),
          _Version(release, key: ValueKey('release-${release.version}'), installed: release.version == own),
        ],
      ],
    );
  }
}

/// The version an update brings, as the update's feed tells it; null while none is known.
Release? newsOf(UpdateReport report) => switch (report.stage) {
  UpdateStage.found || UpdateStage.loading || UpdateStage.preparing || UpdateStage.ready
      when report.version.isNotEmpty =>
    (version: report.version, date: null, lines: releaseLines(report.notes)),
  _ => null,
};

class _Version extends StatelessWidget {
  const _Version(this.release, {super.key, required this.installed});

  final Release release;
  final bool installed;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, text = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.25,
      children: [
        Row(
          spacing: gap,
          children: [
            Expanded(
              child: Wrap(
                spacing: gap,
                runSpacing: gap / 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(header: true, child: Text(release.version, style: text.lg.bold)),
                  if (installed) const _Installed(),
                ],
              ),
            ),
            if (release.date case final date?)
              Text('${date.day} ${monthNames[date.month - 1]} ${date.year}', style: text.mutedSm),
          ],
        ),
        WhatsNewList(release.lines),
      ],
    );
  }
}

class _Installed extends StatelessWidget {
  const _Installed();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, gap = tokens.gap;
    return DecoratedBox(
      key: const Key('release-installed'),
      decoration: BoxDecoration(color: tokens.tag, borderRadius: context.theme.style.borderRadius.sm),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gap * 0.75, vertical: gap / 4),
        child: Text('Installed', style: context.text.xs.medium.copyWith(color: tokens.link)),
      ),
    );
  }
}
