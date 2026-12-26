import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../platform/system_words.dart';

/// What encryption does, shown before it is turned on: a note as its owner reads it beside the same
/// note as anyone else gets it, a sentence, what stays readable, and the warning about the key. A
/// [git] vault's files are scrambled in the repository, a local one's in the folder.
class EncryptionExplained extends StatelessWidget {
  const EncryptionExplained({super.key, required this.git});

  final bool git;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, words = SystemWords.here;
    final body = context.text.sm.copyWith(height: 1.45), orange = context.tokens.named.orange;
    return Column(
      key: const Key('encryption-explained'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 2,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap * 1.5,
            children: [
              Expanded(
                child: _Picture(
                  icon: FLucideIcons.lockOpen,
                  caption: git ? 'On your devices' : 'In Note Duo',
                  page: const _ReadableNote(),
                ),
              ),
              Expanded(
                child: _Picture(
                  icon: AppIcons.encrypted,
                  caption: git ? 'In the repository' : 'In any other app',
                  page: const _ScrambledNote(),
                ),
              ),
            ],
          ),
        ),
        Text(
          git
              ? 'Only your devices can read your notes. File names, sizes and dates stay visible.'
              : 'Other apps and copies of the folder can’t read your notes. File names, sizes and dates stay visible.',
          style: body,
        ),
        for (final (icon, text) in [
          if (git)
            (
              AppIcons.pdf,
              'PDFs aren’t encrypted in the repository, so ink on them uploads quickly. Keep private '
                  'PDFs elsewhere.',
            ),
          if (git && words.isDesktop)
            (
              FLucideIcons.laptop,
              'The files on this ${words.deviceName} aren’t encrypted. Anyone who can use your account '
                  'here can read them.',
            ),
          if (!git)
            (
              FLucideIcons.search,
              'Search keeps the text of your notes in Note Duo’s own folder on this ${words.deviceName}, not encrypted.',
            ),
          // Android has no such protection for single files.
          if (words.platform == TargetPlatform.iOS)
            (
              FLucideIcons.smartphone,
              'While this ${words.deviceName} is locked, the vault’s files can’t be read.',
            ),
        ])
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: gap * 1.5,
            children: [
              Icon(icon, size: 18 * context.tokens.scaling, color: context.theme.colors.mutedForeground),
              Expanded(child: Text(text, style: context.text.mutedSm.copyWith(height: 1.45))),
            ],
          ),
        Container(
          key: const Key('encryption-warning'),
          padding: EdgeInsets.all(gap * 1.75),
          decoration: BoxDecoration(
            color: context.tokens.wash(orange),
            borderRadius: context.theme.style.borderRadius.lg,
            border: Border.all(color: orange.withValues(alpha: 0.4)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: gap * 1.5,
            children: [
              Icon(AppIcons.warning, size: 22 * context.tokens.scaling, color: orange),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: gap / 2,
                  children: [
                    Text('Keep your recovery phrase safe', style: context.text.md.semiBold),
                    Text(
                      'Your key is stored in ${words.vaultKeyStore}, and you get 24 words to write down. If '
                      'you lose both, nobody can open the vault, including Note Duo.',
                      style: body,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A page and who sees it so.
class _Picture extends StatelessWidget {
  const _Picture({required this.icon, required this.caption, required this.page});

  final IconData icon;
  final String caption;
  final Widget page;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, colors = context.theme.colors, muted = context.text.mutedSm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: Container(
              constraints: BoxConstraints(minHeight: 120 * context.tokens.scaling),
              padding: EdgeInsets.all(gap * 1.5),
              decoration: BoxDecoration(
                color: colors.muted,
                borderRadius: context.theme.style.borderRadius.md,
              ),
              child: page,
            ),
          ),
        ),
        Text.rich(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(icon, size: 14 * context.tokens.scaling, color: muted.color),
              ),
              TextSpan(text: ' $caption'),
            ],
          ),
          textAlign: TextAlign.center,
          style: muted,
        ),
      ],
    );
  }
}

class _ReadableNote extends StatelessWidget {
  const _ReadableNote();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: context.tokens.gap / 2,
    children: [
      Text('Trip to Rome', style: context.text.sm.semiBold),
      Text('Train at 9:40.\nThe Pantheon is free on Sundays.', style: context.text.xs.copyWith(height: 1.45)),
    ],
  );
}

/// The same note as git-crypt writes it: its header, then bytes.
class _ScrambledNote extends StatelessWidget {
  const _ScrambledNote();

  static final _bytes = [
    for (final byte in utf8.encode('Trip to Rome, the Pantheon is free')) ((byte * 73 + 41) & 0xFF),
  ].map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');

  @override
  Widget build(BuildContext context) =>
      Text('GITCRYPT $_bytes', style: context.text.mono.copyWith(height: 1.5), overflow: TextOverflow.fade);
}
