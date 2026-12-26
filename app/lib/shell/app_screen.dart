import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_keys.dart';

/// The app's three screens (separate top-level screens, switched on the sidebar's bar;
/// internal 890, 896): Notes is the vault's tabs, To-do and Calendar their own pages and
/// sidebars.
enum AppScreen {
  notes('Notes', AppIcons.notes),
  todo('To-do', AppIcons.todo),
  calendar('Calendar', AppIcons.calendar);

  const AppScreen(this.label, this.icon);

  final String label;
  final IconData icon;

  /// ⌃1–⌃3 (⌘1–⌘9 are the tabs).
  SingleActivator get key => AppKeys.screen(index + 1);

  /// Its command's id (`appCommands`).
  String get command => 'app.screen.$name';

  static AppScreen? named(String? name) => values.where((s) => s.name == name).firstOrNull;

  /// The one last open on this device; Notes when none is.
  static const preference = Preference<AppScreen>('shell.screen', _saved, encode: Saved.name);

  static AppScreen _saved(Object? name) => named(Saved.text(name)) ?? notes;
}

/// The screen on show, the one last open on this device at launch ([AppScreen.preference];
/// the workspace waits for the preferences before it shows). A page opened anywhere (a link,
/// the quick switcher, a new note: [pageRequestProvider]) brings Notes back.
final appScreenProvider = NotifierProvider<AppScreenNow, AppScreen>(AppScreenNow.new);

class AppScreenNow extends Notifier<AppScreen> {
  @override
  AppScreen build() {
    ref.listen(pageRequestProvider, (_, _) => go(AppScreen.notes));
    return ref.read(AppScreen.preference.provider);
  }

  void go(AppScreen screen) {
    if (screen == state) return;
    state = screen;
    unawaited(ref.read(devicePreferencesProvider.notifier).set(AppScreen.preference, screen));
  }
}

/// The screens on the solid bar ([FloatingNavBar]), [selected] on its selection, its items
/// [item] big ([FloatingNavBar.itemFor]).
FloatingNavBar appScreenBar({
  required AppScreen selected,
  required ValueChanged<AppScreen> onSelect,
  required Size item,
  VoidCallback? onReselect,
}) => FloatingNavBar(
  key: const Key('screen-bar'),
  items: [for (final s in AppScreen.values) (key: Key('nav-${s.name}'), icon: s.icon, label: s.label)],
  selected: selected.index,
  onSelect: (i) => onSelect(AppScreen.values[i]),
  item: item,
  onReselect: onReselect,
);
