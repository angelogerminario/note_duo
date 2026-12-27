import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../editor/caret_speed.dart';
import '../../editor/editor_scope.dart';
import '../../editor/note_mode.dart';
import '../../services/services.dart';
import 'update_card.dart';

/// Settings › Editor: how notes open, the caret's speed, how wide their text may grow (device preferences,
/// kept in Application Support, never in a vault).
class EditorOptions extends ConsumerWidget {
  const EditorOptions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: context.tokens.gap * 3,
    children: [
      SettingsSection(
        title: 'Notes',
        children: [
          SettingsChoice<NoteMode>(
            id: 'default-note-mode',
            icon: FLucideIcons.bookOpen,
            title: 'Open in',
            value: ref.watch(defaultNoteModeProvider),
            values: NoteMode.values,
            label: (m) => m.label,
            onChanged: ref.read(defaultNoteModeProvider.notifier).choose,
          ),
        ],
      ),
      if (ToolbarShown.counts(context))
        SettingsSection(
          title: 'Toolbar',
          children: [
            SettingsChoice<ToolbarShown>(
              id: 'editor-toolbar',
              icon: FLucideIcons.type,
              title: 'Show',
              value: ref.watch(ToolbarShown.preference.provider),
              values: ToolbarShown.values,
              label: (t) => t.label,
              onChanged: (t) =>
                  ref.read(devicePreferencesProvider.notifier).set(ToolbarShown.preference, t).ignore(),
            ),
          ],
        ),
      SettingsSection(
        title: 'Cursor',
        children: [
          SettingsChoice<CaretSpeed>(
            id: 'caret-speed',
            icon: FLucideIcons.textCursor,
            title: 'Speed',
            value: ref.watch(CaretSpeed.preference.provider),
            values: CaretSpeed.values,
            label: (s) => s.label,
            onChanged: (s) =>
                ref.read(devicePreferencesProvider.notifier).set(CaretSpeed.preference, s).ignore(),
          ),
        ],
      ),
      SettingsSection(
        title: 'Page',
        children: [
          SettingsChoice<PageWidth>(
            id: 'page-width',
            icon: FLucideIcons.ruler,
            title: 'Width',
            value: ref.watch(pageWidthProvider),
            values: PageWidth.values,
            label: (w) => w.label,
            onChanged: ref.read(pageWidthProvider.notifier).choose,
          ),
        ],
      ),
      SettingsSection(
        title: 'Web',
        children: [
          SettingsChoice<WebContent>(
            id: 'web-content',
            icon: FLucideIcons.globe,
            title: 'Load pictures and pages',
            value: ref.watch(WebContent.preference.provider),
            values: WebContent.values,
            label: (w) => w.label,
            onChanged: (w) =>
                ref.read(devicePreferencesProvider.notifier).set(WebContent.preference, w).ignore(),
          ),
        ],
      ),
    ],
  );
}

/// Settings › About: the app's update where it can update itself ([UpdateCard]), the build (it opens What's New), the file format, the licenses, the error log and (for the developer) the
/// design gallery and the test vault's switch. [titled]: with its "About" heading (on a phone's list of Settings).
class AboutRows extends ConsumerWidget {
  const AboutRows({
    super.key,
    required this.onErrorLog,
    required this.onWhatsNew,
    required this.onLicenses,
    this.onOpenGallery,
    this.titled = false,
  });

  /// Opens Settings › Error Log.
  final VoidCallback onErrorLog;

  /// Opens Settings › What's New.
  final VoidCallback onWhatsNew;

  /// Opens Settings › Licenses.
  final VoidCallback onLicenses;

  /// Opens the design gallery, a screen of its own.
  final VoidCallback? onOpenGallery;
  final bool titled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final about = _about(ref);
    if (!ref.watch(appUpdateProvider.select((u) => u.supported))) return about;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 3,
      children: [
        UpdateCard(onWhatsNew: onWhatsNew),
        const UpdateSwitch(),
        about,
      ],
    );
  }

  Widget _about(WidgetRef ref) => _rows(ref, developer: ref.watch(developerRowsProvider));

  Widget _rows(WidgetRef ref, {required bool developer}) => SettingsSection(
    title: titled ? 'About' : null,
    children: [
      SettingsLink(
        key: const Key('settings-version'),
        icon: AppIcons.info,
        title: 'Version',
        value: describeBuild(),
        onPressed: onWhatsNew,
      ),
      const SettingsValue(icon: FLucideIcons.fileCode, title: 'File format', value: 'Obsidian Markdown'),
      SettingsLink(
        key: const Key('settings-licenses'),
        icon: FLucideIcons.scale,
        title: 'Licenses',
        onPressed: onLicenses,
      ),
      SettingsLink(
        key: const Key('settings-error-log'),
        icon: FLucideIcons.bug,
        title: 'Error Log',
        value: switch (ErrorLog.count(ref.watch(errorLogTextProvider).value ?? '')) {
          0 => 'None',
          1 => '1 error',
          final n => '$n errors',
        },
        onPressed: onErrorLog,
      ),
      if (developer && onOpenGallery != null)
        SettingsLink(
          key: const Key('open-gallery'),
          icon: AppIcons.color,
          title: 'Design Gallery',
          onPressed: onOpenGallery,
        ),
      if (developer)
        SettingsSwitch(
          switchKey: const Key('vault-mock-notes'),
          icon: FLucideIcons.flaskConical,
          title: 'Test Vault',
          detail: 'New vaults start with demo files',
          value: ref.watch(generatedNotesProvider),
          onChanged: ref.read(generatedNotesProvider.notifier).set,
        ),
    ],
  );
}
