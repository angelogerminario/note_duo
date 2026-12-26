/// Settings: the open vault's pages, the device's (appearance, editor, git accounts) and
/// About, on a screen of its own. The shell opens it (`openSettings`) from the sidebar's foot,
/// the palette, the menu bar and ⌘,.
library;

export 'settings_pages.dart' show SettingsPage;
export 'settings_screen.dart' show SettingsLinks, SettingsScreen, openSettings;
