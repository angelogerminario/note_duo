import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../services/services.dart';

/// A calendar subscribed to by link (FILE_FORMATS.md "Subscriptions"): an iCalendar feed,
/// read-only, kept in the vault's `.noteduo/subscriptions.json` so every device has it.
@immutable
final class Subscription {
  const Subscription({required this.id, required this.url, required this.name, required this.color});

  /// A short random name (`[a-z0-9]`), the same on every device.
  final String id;

  /// The link as it was pasted (`webcal://…`).
  final String url;
  final String name;

  /// A named colour or `#RRGGBB`.
  final String color;

  /// Its calendar's id: what a device keeps hidden.
  String get calendarId => feedCalendarId(id);

  Subscription copyWith({String? name, String? color}) =>
      Subscription(id: id, url: url, name: name ?? this.name, color: color ?? this.color);

  Map<String, Object?> toJson() => {'color': color, 'id': id, 'name': name, 'url': url};

  /// Whether [id] can name a copy on this device. The file comes with the vault, and the id becomes a
  /// file's name.
  static bool isId(String id) => RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id) && !id.contains('\n');

  /// An entry of the file; null without a good `id` ([isId]) or a `url` (such an entry is kept as it is).
  static Subscription? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], url = json['url'], name = json['name'], color = json['color'];
    if (id is! String || !isId(id) || url is! String || url.trim().isEmpty) return null;
    return Subscription(
      id: id,
      url: url,
      name: name is String && name.trim().isNotEmpty ? name : (Uri.tryParse(url)?.host ?? url),
      color: color is String && color.isNotEmpty ? color : 'blue',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Subscription &&
      other.id == id &&
      other.url == url &&
      other.name == name &&
      other.color == color;

  @override
  int get hashCode => Object.hash(id, url, name, color);
}

/// A subscription's calendar id (`feed:q8f3k2`).
String feedCalendarId(String id) => 'feed:$id';

/// Whether calendar [id] is a subscription's.
bool isFeedId(String id) => id.startsWith('feed:');

/// The subscriptions file's contents: the ones read, in order, every entry as it was (the
/// ones that can't be read are written back untouched) and the file's other keys (its
/// `version`: a newer file's is kept).
typedef SubscriptionsFile = ({List<Subscription> list, List<Object?> raw, Map<String, Object?> rest});

/// The open vault's subscriptions, as `.noteduo/subscriptions.json` has them; empty without a
/// vault or a file. Read again when the file changes (another device through sync).
final subscriptionsProvider = AsyncNotifierProvider<Subscriptions, SubscriptionsFile>(
  Subscriptions.new,
  retry: (_, _) => null,
);

class Subscriptions extends AsyncNotifier<SubscriptionsFile> {
  /// The file's name in `.noteduo/`.
  static const fileName = 'subscriptions';
  static final path = Vault.metadataFolder.child('$fileName.json')!;
  static const SubscriptionsFile empty = (list: [], raw: [], rest: {});

  Future<void> _saving = Future.value();

  @override
  Future<SubscriptionsFile> build() async {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session == null) return empty;
    onMetadataChange(ref, session, path, () => _reread(session));
    return _read(session);
  }

  static Future<SubscriptionsFile> _read(VaultSession session) async {
    try {
      final json = await session.vault.readMetadata(fileName);
      if (json is! Map) return empty;
      final raw = json['calendars'] is List ? List<Object?>.of(json['calendars'] as List) : <Object?>[];
      final rest = {...json.cast<String, Object?>()}..remove('calendars');
      return (list: [for (final e in raw) ?Subscription.fromJson(e)], raw: raw, rest: rest);
    } on Object {
      return empty; // none, or unreadable: none shows
    }
  }

  Future<void> _reread(VaultSession session) async {
    final read = await _read(session);
    if (ref.mounted && ref.read(openVaultProvider).value == session) state = AsyncData(read);
  }

  /// Whether the vault takes changes (a picked folder doesn't).
  bool get canEdit => !(ref.read(openVaultProvider).value?.readOnly ?? true);

  /// A free id for a new subscription.
  String freshId() {
    final taken = {for (final s in state.value?.list ?? const <Subscription>[]) s.id};
    final random = math.Random();
    String one() => String.fromCharCodes([
      for (var i = 0; i < 6; i++) 'abcdefghijklmnopqrstuvwxyz0123456789'.codeUnitAt(random.nextInt(36)),
    ]);
    var id = one();
    while (taken.contains(id)) {
      id = one();
    }
    return id;
  }

  /// Subscription [id] ([freshId]) to [url], named [name], in [color], at the list's end.
  Future<void> add({required String id, required String url, required String name, required String color}) =>
      _change((raw) => [...raw, Subscription(id: id, url: url.trim(), name: name, color: color).toJson()]);

  Future<void> rename(String id, String name) => _edit(id, (s) => s.copyWith(name: name));
  Future<void> recolor(String id, String color) => _edit(id, (s) => s.copyWith(color: color));

  Future<void> remove(String id) => _change(
    (raw) => [
      for (final e in raw)
        if (Subscription.fromJson(e)?.id != id) e,
    ],
  );

  Future<void> _edit(String id, Subscription Function(Subscription) change) => _change(
    (raw) => [
      for (final e in raw)
        switch (Subscription.fromJson(e)) {
          final s? when s.id == id => {...(e as Map).cast<String, Object?>(), ...change(s).toJson()},
          _ => e,
        },
    ],
  );

  /// The entries changed by [change], shown at once and written after the saves before it;
  /// throws [VaultReadOnly] in a vault that can't be written.
  Future<void> _change(List<Object?> Function(List<Object?> raw) change) async {
    final session = ref.read(openVaultProvider).value;
    if (session == null) return;
    if (session.readOnly) throw const VaultReadOnly();
    final raw = change(state.value?.raw ?? const []), rest = state.value?.rest ?? const {};
    state = AsyncData((list: [for (final e in raw) ?Subscription.fromJson(e)], raw: raw, rest: rest));
    final version = rest['version'] is int && (rest['version'] as int) > 1 ? rest['version'] : 1;
    final json = {...rest, 'calendars': raw, 'version': version};
    final write = _saving.catchError((Object _) {}).then((_) => session.vault.writeMetadata(fileName, json));
    _saving = write;
    return write;
  }
}
