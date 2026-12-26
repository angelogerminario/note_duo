import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart' show DeepCollectionEquality;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import 'app_directories.dart';
import 'atomic_file.dart';
import 'save_problems.dart';
import 'vault_registry.dart' show noRetry;

/// One setting kept on this device, declared by the part of the app that owns it (internal
/// 1263): its key in `preferences.json`, `<owner>.<name>`; how a saved value reads ([decode]:
/// a missing one, or one of another type, reads as the setting's default); how a value is
/// written ([encode]; none: as it is; null removes the key).
final class Preference<T> {
  const Preference(this.key, this.decode, {this.encode});

  final String key;
  final T Function(Object? saved) decode;
  final Object? Function(T value)? encode;

  /// The setting, for `ref.watch` or `ref.read`; watched by its own saved value, so another
  /// setting saved tells its readers nothing (internal 1010).
  ProviderListenable<T> get provider =>
      devicePreferencesProvider.select((p) => p.value?.json[key]).select(decode);
}

/// How [Preference]s read their saved values: a value of another type reads as none.
abstract final class Saved {
  static String? text(Object? saved) => saved is String ? saved : null;

  /// An enum's value, written by its name.
  static String name(Enum value) => value.name;

  static int? number(Object? saved) => saved is int ? saved : null;

  /// False unless true was saved.
  static bool flag(Object? saved) => saved == true;

  static List<String> texts(Object? saved) => saved is List ? [...saved.whereType<String>()] : const [];

  static Set<String> textSet(Object? saved) => saved is List ? {...saved.whereType<String>()} : const {};

  /// A set written sorted, so the file doesn't change with the set's order.
  static List<String>? sorted(Set<String> value) => value.isEmpty ? null : ([...value]..sort());

  static Map<String, Object?>? map(Object? saved) => saved is Map<String, Object?> ? saved : null;
}

/// The app's settings for this device (internal DESIGN §2): the same for every vault, kept in
/// Application Support, never in a vault. Each setting is a [Preference] its owner declares;
/// keys this version doesn't know are kept as read.
final class DevicePreferences {
  const DevicePreferences([this.json = const {}]);

  /// [json] as `preferences.json` holds it, the keys versions before 1263 used moved to their
  /// names now (internal 1263).
  factory DevicePreferences.saved(Map<String, Object?> json) {
    final moved = {...json};
    for (final MapEntry(key: before, value: now) in _renamed.entries) {
      if (moved.remove(before) case final value? when !moved.containsKey(now)) moved[now] = value;
    }
    // One country before the list (internal 1008): `''` for none.
    final country = moved.remove('holidayCountry'), region = moved.remove('holidayRegion');
    if (country is String && !moved.containsKey('planner.holidays')) {
      moved['planner.holidays'] = [
        if (country.isNotEmpty) {'country': country, 'region': ?region},
      ];
    }
    return DevicePreferences(moved);
  }

  static const _renamed = {
    'theme': 'appearance.theme',
    'pageWidth': 'note.pageWidth',
    'noteMode': 'note.mode',
    'outlineDepth': 'outline.depth',
    'recentLayout': 'home.recentLayout',
    'canvasToolbarEdge': 'canvas.toolbarEdge',
    'canvasGrid': 'canvas.grid',
    'foldedSections': 'sidebar.folded',
    'customColors': 'colors.custom',
    'screen': 'shell.screen',
    'calendarView': 'planner.calendarView',
    'todoView': 'planner.todoView',
    'showDone': 'planner.showDone',
    'showPlannerFiles': 'planner.showFiles',
    'holidays': 'planner.holidays',
    'hiddenCalendars': 'planner.hiddenCalendars',
    'hiddenTodoLists': 'planner.hiddenTodoLists',
    'vaultLock': 'vault.lock',
  };

  /// What `preferences.json` holds.
  final Map<String, Object?> json;

  T get<T>(Preference<T> preference) => preference.decode(json[preference.key]);

  /// [preference] made [value] (one that writes as null: the key removed, the default).
  DevicePreferences withValue<T>(Preference<T> preference, T value) {
    final saved = switch (preference.encode) {
      final encode? => encode(value),
      null => value,
    };
    return DevicePreferences(
      saved == null ? ({...json}..remove(preference.key)) : {...json, preference.key: saved},
    );
  }

  static const _equality = DeepCollectionEquality();

  // By value, whatever the keys' order (a map read back from the file).
  @override
  bool operator ==(Object other) => other is DevicePreferences && _equality.equals(other.json, json);

  @override
  int get hashCode => _equality.hash(json);
}

/// Where [DevicePreferences] are kept.
abstract interface class PreferencesStore {
  /// The saved JSON object, or null (none saved, unreadable).
  Future<Map<String, Object?>?> load();

  Future<void> save(Map<String, Object?> json);
}

/// `preferences.json` in Application Support. Writes are atomic (temp + rename); an
/// unreadable file counts as none (the defaults).
final class FilePreferencesStore implements PreferencesStore {
  FilePreferencesStore(this.path);

  final String path;

  @override
  Future<Map<String, Object?>?> load() async {
    try {
      return switch (jsonDecode(await File(path).readAsString())) {
        final Map<String, Object?> json => json,
        _ => null,
      };
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> save(Map<String, Object?> json) async {
    await writeFileAtomically(path, const JsonEncoder.withIndent('  ').convert(json));
  }
}

/// In memory (widget tests).
final class MemoryPreferencesStore implements PreferencesStore {
  MemoryPreferencesStore([this.saved]);

  Map<String, Object?>? saved;
  int saves = 0;

  @override
  Future<Map<String, Object?>?> load() async => saved;

  @override
  Future<void> save(Map<String, Object?> json) async {
    saved = json;
    saves++;
  }
}

/// The device's preferences file; tests override it with a [MemoryPreferencesStore].
final preferencesStoreProvider = FutureProvider<PreferencesStore>((ref) async {
  final dirs = await ref.watch(appDirectoriesProvider.future);
  return FilePreferencesStore('${dirs.support}/preferences.json');
}, retry: noRetry);

/// The device's preferences, read once and saved on each change. A store that can't be
/// reached (no app folders) gives the defaults.
final devicePreferencesProvider = AsyncNotifierProvider<DevicePreferencesNotifier, DevicePreferences>(
  DevicePreferencesNotifier.new,
  retry: noRetry,
);

class DevicePreferencesNotifier extends AsyncNotifier<DevicePreferences> {
  Future<void> _saving = Future.value();

  @override
  Future<DevicePreferences> build() async {
    try {
      final store = await ref.watch(preferencesStoreProvider.future);
      return DevicePreferences.saved(await store.load() ?? const {});
    } on Object {
      return const DevicePreferences();
    }
  }

  /// Applies [edit] and saves the result. Changes run one after another, each on the last
  /// one's result.
  Future<void> change(DevicePreferences Function(DevicePreferences) edit) =>
      _saving = _saving.catchError((Object _) {}).then((_) async {
        if (!ref.mounted) return; // the app is closing
        final current = await future;
        final next = edit(current);
        if (next == current) return;
        state = AsyncData(next);
        try {
          await (await ref.read(preferencesStoreProvider.future)).save(next.json);
        } on Object catch (error, stack) {
          ref.read(saveProblemsProvider.notifier).report('the settings', error, stack);
          rethrow;
        }
      });

  /// [preference] made [value], saved.
  Future<void> set<T>(Preference<T> preference, T value) => change((p) => p.withValue(preference, value));

  /// Completes when the changes asked for so far are saved (or failed).
  Future<void> flush() => _saving.catchError((Object _) {});
}
