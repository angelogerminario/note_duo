import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/file_views.dart';
import '../../services/services.dart';
import 'file_actions.dart';
import 'file_facts.dart';

/// The page of a file the app doesn't draw or can't play: its icon, name, kind, size and date;
/// Open (its own app, on a computer) and Share, where the system has them; the notes that use it.
class FileCard extends ConsumerWidget {
  const FileCard({super.key, required this.path, this.message});

  final VaultPath path;

  /// Why it isn't shown, when it is of a kind that is ("This video can’t be played here.").
  final String? message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens, colors = context.theme.colors;
    final item = ref.watch(fileItemProvider(path));
    final views = ref.watch(fileViewsProvider), ready = ref.watch(readableFilesProvider) != null;
    return ColoredBox(
      color: colors.background,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.padding),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 420 * tokens.scaling),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: tokens.gap * 2,
              children: [
                FCard(
                  child: Padding(
                    padding: EdgeInsets.all(tokens.padding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: tokens.gap,
                      children: [
                        Container(
                          height: 140 * tokens.scaling,
                          decoration: BoxDecoration(
                            color: colors.muted,
                            borderRadius: BorderRadius.all(tokens.corner(10)),
                          ),
                          child: Icon(
                            itemIcon(path.kind),
                            size: 56 * tokens.scaling,
                            color: colors.mutedForeground,
                          ),
                        ),
                        SizedBox(height: tokens.gap / 2),
                        Text(
                          path.stem,
                          key: const Key('file-card-name'),
                          style: context.text.heading,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          [
                            kindText(path),
                            if (item != null) ...[fileSizeText(item.size), dateText(item)],
                          ].join(' · '),
                          key: const Key('file-card-facts'),
                          style: context.text.mutedSm,
                        ),
                        if (message case final message?) Text(message, style: context.text.sm),
                        if (views.canOpen || views.canShare)
                          Padding(
                            padding: EdgeInsets.only(top: tokens.gap),
                            child: Row(
                              spacing: tokens.gap,
                              children: [
                                if (views.canOpen)
                                  Expanded(
                                    child: FButton(
                                      key: const Key('file-other-open'),
                                      prefix: const Icon(AppIcons.openInApp),
                                      onPress: ready
                                          ? () => unawaited(openInItsApp(context, ref, path))
                                          : null,
                                      child: const Text('Open'),
                                    ),
                                  ),
                                if (views.canShare)
                                  Expanded(
                                    child: Builder(
                                      builder: (context) => FButton(
                                        key: const Key('file-other-share'),
                                        variant: views.canOpen ? .outline : .primary,
                                        prefix: const Icon(AppIcons.share),
                                        onPress: ready ? () => _share(context, ref) : null,
                                        child: const Text('Share'),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                _uses(context, ref),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _share(BuildContext context, WidgetRef ref) {
    final box = context.findRenderObject()! as RenderBox;
    unawaited(shareFile(context, ref, path, box.localToGlobal(Offset.zero) & box.size));
  }

  /// "Used in Weekend".
  Widget _uses(BuildContext context, WidgetRef ref) {
    final uses = ref.watch(fileUsesProvider(path)).value ?? const <VaultPath>[];
    if (uses.isEmpty) return const SizedBox.shrink();
    const most = 3;
    final style = context.text.mutedSm;
    return Wrap(
      spacing: context.tokens.gap,
      runSpacing: context.tokens.gap / 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Icon(AppIcons.note, size: 16, color: style.color),
        Text('Used in', style: style),
        for (final use in uses.take(most)) FileUseLink(path: use),
        if (uses.length > most) Text('and ${uses.length - most} more', style: style),
      ],
    );
  }
}
