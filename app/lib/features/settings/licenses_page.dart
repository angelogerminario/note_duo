import 'package:flutter/foundation.dart' show LicenseEntry, LicenseParagraph, LicenseRegistry;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../services/license_texts.dart';
import 'settings_scroll.dart';

/// What Settings › Licenses lists, each with a page of texts.
enum LicenseGroup {
  own('Note Duo'),
  fonts('Fonts'),
  libraries('Libraries and Data'),
  packages('Flutter and Packages');

  const LicenseGroup(this.title);

  final String title;

  /// The app's own is registered under its name, the workspace's under pub's. Null: not in the list.
  static LicenseGroup? of(LicenseEntry entry) => switch (entry) {
    BundledLicense(isFont: true) => fonts,
    BundledLicense(:final packages) when packages.first == own.title => own,
    BundledLicense() => libraries,
    _ when licenseOwners(entry).every((name) => name == 'note_duo_workspace') => null,
    _ => packages,
  };
}

final licenseTextsProvider = FutureProvider.autoDispose.family<List<LicenseText>, LicenseGroup>((
  ref,
  group,
) async {
  final entries = await LicenseRegistry.licenses.where((e) => LicenseGroup.of(e) == group).toList();
  return licenseTexts(entries);
});

/// Settings › About › Licenses: the app's own, then the others' in three groups. [open] shows one
/// ([LicensePage]).
class LicensesPage extends StatelessWidget {
  const LicensesPage({super.key, required this.open});

  final ValueChanged<LicenseGroup> open;

  @override
  Widget build(BuildContext context) {
    Widget row(LicenseGroup group, {String? value}) => SettingsLink(
      key: Key('licenses-${group.name}'),
      title: group.title,
      value: value,
      onPressed: () => open(group),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 3,
      children: [
        SettingsSection(children: [row(LicenseGroup.own, value: 'AGPL 3')]),
        SettingsSection(
          title: 'Other Software',
          children: [
            for (final group in LicenseGroup.values)
              if (group != LicenseGroup.own) row(group),
          ],
        ),
      ],
    );
  }
}

/// A group's texts, a line between them: who uses it, then the text. Built a paragraph at a time.
class LicensePage extends ConsumerWidget {
  const LicensePage(this.group, {super.key, required this.beside});

  final LicenseGroup group;

  /// Beside the sidebar ([SettingsPageList.beside]).
  final bool beside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final texts = ref.watch(licenseTextsProvider(group)).value ?? const <LicenseText>[];
    // An owner, a paragraph, or null: the line before the next text.
    final parts = <Object?>[
      for (final (i, text) in texts.indexed) ...[if (i > 0) null, ...text.owners.entries, ...text.paragraphs],
    ];
    final gap = context.tokens.gap;
    return SettingsPageList(
      id: 'settings-licenses-${group.name}',
      beside: beside,
      itemCount: parts.length,
      itemBuilder: (context, i) => switch (parts[i]) {
        MapEntry<String, Set<String>>(key: final name, value: final lines) => Padding(
          padding: EdgeInsets.only(bottom: gap * 1.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(name, style: context.text.md.semiBold),
              if (lines.isNotEmpty) Text(lines.join('\n'), style: context.text.sm),
            ],
          ),
        ),
        LicenseParagraph(:final text, :final indent) => Padding(
          padding: EdgeInsets.only(bottom: gap * 1.5, left: indent > 0 ? gap * 2 * indent : 0),
          child: Text(
            text,
            style: context.text.mutedSm,
            textAlign: indent == LicenseParagraph.centeredIndent ? TextAlign.center : null,
          ),
        ),
        _ => Padding(
          padding: EdgeInsets.symmetric(vertical: gap * 3),
          child: const Rule(),
        ),
      },
    );
  }
}
