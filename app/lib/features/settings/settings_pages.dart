import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../appearance/appearance.dart';
import '../../design/design.dart';
import '../../git_ui/encryption_page.dart';
import '../../git_ui/git_accounts_page.dart';
import '../../git_ui/git_sync_page.dart';
import '../../services/services.dart';
import 'app_section.dart';
import 'appearance_page.dart';
import 'device_section.dart';
import 'error_log_page.dart';
import 'licenses_page.dart';
import 'notifications_page.dart';
import 'vault_lock_page.dart';
import 'vault_page.dart';
import 'vault_rows.dart';
import 'whats_new_page.dart';

/// A page of Settings: its title and its icon in the sidebar. [ofVault] pages belong to the open vault (none
/// before one is open).
enum SettingsPage {
  /// The open vault: which it is, and its folders ([VaultPage]). A phone's list has the vault at
  /// its top, so there this is only its folders.
  vault('Vault', AppIcons.vault, ofVault: true),
  git('Sync', FLucideIcons.gitBranch, ofVault: true),
  encryption('Encryption', AppIcons.encrypted, ofVault: true),
  lock('Vault Lock', FLucideIcons.scanFace, ofVault: true),
  appearance('Appearance', FLucideIcons.sunMoon),
  text('Text', FLucideIcons.type),
  colors('Colors', AppIcons.color),

  /// One of the colours; its title is the colour's name.
  color('Color', AppIcons.color),

  /// This device's sizes and haptics, on a phone (in a window they are on [appearance] itself).
  device('This Device', FLucideIcons.smartphone),
  editor('Editor', FLucideIcons.textCursorInput),
  notifications('Notifications', AppIcons.reminder),
  gitAccounts('Git Accounts', FLucideIcons.circleUser),
  about('About', AppIcons.info),
  whatsNew('What’s New', FLucideIcons.sparkles),
  licenses('Licenses', FLucideIcons.scale),

  /// A group of licenses; its title is the group's.
  license('License', FLucideIcons.scale),
  errorLog('Error Log', FLucideIcons.bug);

  const SettingsPage(this.title, this.icon, {this.ofVault = false});

  final String title;
  final IconData icon;
  final bool ofVault;

  /// The page this one is opened from (the Error Log from About, Colors from Appearance); null for the sidebar's.
  SettingsPage? get parent => switch (this) {
    errorLog || whatsNew || licenses => about,
    license => licenses,
    text || colors || device => appearance,
    color => colors,
    _ => null,
  };

  /// The sidebar's page this one is under (itself, when it is one).
  SettingsPage get top => parent?.top ?? this;

  /// It scrolls by itself (`SettingsPageList`).
  bool get isList => this == license;

  /// The pages from the sidebar's to this one.
  List<SettingsPage> get path => [...?parent?.path, this];

  /// The pages of the sidebar, in its groups. Appearance is the vault's while one is open (its
  /// theme travels with the vault: FILE_FORMATS.md "Appearance"), the app's before.
  static const vaultPages = [vault, appearance, git, encryption, lock];
  static List<SettingsPage> appPages({required bool hasVault}) => [
    if (!hasVault) appearance,
    editor,
    notifications,
    gitAccounts,
    about,
  ];
}

/// What a page shows (under its heading on a wide screen, under the app bar on a phone).
/// [open] opens another page, [openColor] a colour's ([color], its key, is the one open), [openLicense] a
/// group of licenses' ([license] is the one open), [back] leaves this one (the [PanelHost]'s). [compact]: on a phone, under its list.
class SettingsPageBody extends ConsumerWidget {
  const SettingsPageBody({
    super.key,
    required this.page,
    required this.open,
    required this.openColor,
    required this.color,
    required this.openLicense,
    required this.license,
    required this.back,
    required this.compact,
    this.openGallery,
  });

  final SettingsPage page;
  final bool compact;
  final ValueChanged<SettingsPage> open;
  final ValueChanged<String> openColor;
  final String color;
  final ValueChanged<LicenseGroup> openLicense;
  final LicenseGroup license;
  final VoidCallback back;
  final VoidCallback? openGallery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final body = switch (page) {
      SettingsPage.vault => VaultPage(card: !compact),
      SettingsPage.git => GitSyncPage(onBack: back),
      SettingsPage.encryption => EncryptionPage(onBack: back),
      SettingsPage.lock => VaultLockPage(onBack: back),
      SettingsPage.appearance => AppearanceSettings(compact: compact, open: open, openColor: openColor),
      SettingsPage.text => const TextSection(),
      SettingsPage.colors => ColorsPage(open: openColor),
      SettingsPage.color => ColorPage(color, key: ValueKey(color)),
      SettingsPage.device => DeviceSection(compact: compact),
      SettingsPage.editor => const EditorOptions(),
      SettingsPage.notifications => const NotificationsPage(),
      SettingsPage.gitAccounts => GitAccountsPage(onBack: back),
      SettingsPage.about => AboutRows(
        onErrorLog: () => open(SettingsPage.errorLog),
        onWhatsNew: () => open(SettingsPage.whatsNew),
        onLicenses: () => open(SettingsPage.licenses),
        onOpenGallery: openGallery,
      ),
      SettingsPage.whatsNew => const WhatsNewPage(),
      SettingsPage.licenses => LicensesPage(open: openLicense),
      SettingsPage.license => LicensePage(license, beside: !compact),
      SettingsPage.errorLog => ErrorLogPage(onBack: back),
    };
    return KeyedSubtree(key: Key('settings-${page.name}-page'), child: body);
  }
}

/// Settings on a phone: the open vault, its pages' rows, then the app's and About.
class SettingsRoot extends ConsumerWidget {
  const SettingsRoot({super.key, required this.open, this.openGallery});

  final ValueChanged<SettingsPage> open;
  final VoidCallback? openGallery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(openVaultProvider).value;
    SettingsLink link(SettingsPage page, String key) =>
        SettingsLink(key: Key(key), icon: page.icon, title: page.title, onPressed: () => open(page));
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 3,
      children: [
        if (session != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: context.tokens.gap * 1.5,
            children: [
              VaultCard(session: session),
              SettingsSection(
                children: [
                  link(SettingsPage.appearance, 'settings-appearance'),
                  SettingsLink(
                    key: const Key('settings-folders'),
                    icon: SettingsPage.vault.icon,
                    title: SettingsPage.vault.title,
                    onPressed: () => open(SettingsPage.vault),
                  ),
                  GitSyncLink(onPressed: () => open(SettingsPage.git)),
                  EncryptionLink(onPressed: () => open(SettingsPage.encryption)),
                  LockLink(onPressed: () => open(SettingsPage.lock)),
                ],
              ),
            ],
          ),
        SettingsSection(
          title: 'App',
          children: [
            if (session == null) link(SettingsPage.appearance, 'settings-appearance'),
            link(SettingsPage.editor, 'settings-editor'),
            link(SettingsPage.notifications, 'settings-notifications'),
            link(SettingsPage.gitAccounts, 'settings-git-accounts'),
          ],
        ),
        AboutRows(
          onErrorLog: () => open(SettingsPage.errorLog),
          onWhatsNew: () => open(SettingsPage.whatsNew),
          onLicenses: () => open(SettingsPage.licenses),
          onOpenGallery: openGallery,
          titled: true,
        ),
      ],
    );
    return KeyedSubtree(key: const Key('settings-root'), child: list);
  }
}
