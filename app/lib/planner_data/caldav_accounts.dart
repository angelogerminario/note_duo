import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:caldav/caldav.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../platform/system_words.dart';
import '../services/services.dart';

/// The kinds of CalDAV account the dialog knows: each one's server, what its user name is and
/// where its app password is made (internal 1129).
enum CalDavKind {
  icloud('iCloud', 'caldav.icloud.com'),
  fastmail('Fastmail', 'caldav.fastmail.com'),
  nextcloud('Nextcloud', null),
  other('Other', null);

  const CalDavKind(this.label, this.server);
  final String label;

  /// Its server's address; null: the user types it.
  final String? server;
}

/// A CalDAV account on this device (internal 1128): where its calendars are and who signs in.
/// The list is this device's (`caldav-accounts.json` in Application Support), its password in the
/// Keychain, never in the vault: the vault may be a shared git repository.
@immutable
final class CalDavAccount {
  const CalDavAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.server,
    required this.user,
    required this.home,
  });

  final String id, name, user;
  final CalDavKind kind;

  /// The address typed (or the kind's), and the account's calendar home found there.
  final Uri server, home;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'server': '$server',
    'user': user,
    'home': '$home',
  };

  static CalDavAccount? fromJson(Object? json) {
    if (json is! Map) return null;
    final (id, name, user) = (json['id'], json['name'], json['user']);
    final server = Uri.tryParse('${json['server']}'), home = Uri.tryParse('${json['home']}');
    if (id is! String || name is! String || user is! String || server == null || home == null) return null;
    return CalDavAccount(
      id: id,
      name: name,
      kind: CalDavKind.values.asNameMap()[json['kind']] ?? CalDavKind.other,
      server: server,
      user: user,
      home: home,
    );
  }
}

/// The accounts' passwords: the Keychain, this device only, readable after the first unlock
/// (a sync in the background); memory in tests.
abstract interface class CalDavPasswords {
  Future<String?> read(String account);
  Future<void> write(String account, String password);
  Future<void> delete(String account);
}

final calDavPasswordsProvider = Provider<CalDavPasswords>((ref) => const KeychainCalDavPasswords());

final class KeychainCalDavPasswords implements CalDavPasswords {
  const KeychainCalDavPasswords();

  static const _service = 'app.noteduo.caldav-password';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: _service,
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    mOptions: MacOsOptions(
      accountName: _service,
      accessibility: KeychainAccessibility.first_unlock_this_device,
      usesDataProtectionKeychain: false,
    ),
  );

  @override
  Future<String?> read(String account) => _storage.read(key: account);
  @override
  Future<void> write(String account, String password) => _storage.write(key: account, value: password);
  @override
  Future<void> delete(String account) => _storage.delete(key: account);
}

final class MemoryCalDavPasswords implements CalDavPasswords {
  final passwords = <String, String>{};
  @override
  Future<String?> read(String account) async => passwords[account];
  @override
  Future<void> write(String account, String password) async => passwords[account] = password;
  @override
  Future<void> delete(String account) async => passwords.remove(account);
}

/// A connection to an account's server for [user] with [password] (tests: one in memory).
typedef CalDavConnect = CalDav Function(String user, String password);

final calDavConnectProvider = Provider<CalDavConnect>(
  (ref) =>
      (user, password) => CalDavClient(user: user, password: password),
);

/// Where the accounts and each one's last copy of its calendars are kept on this device
/// (`<support>/caldav-accounts.json`, `<support>/caldav/<id>.json`); tests keep them in memory.
abstract interface class CalDavStore {
  Future<String?> read(String name);
  Future<void> write(String name, String text);
  Future<void> delete(String name);
}

final calDavStoreProvider = FutureProvider<CalDavStore>((ref) async {
  final dirs = await ref.watch(appDirectoriesProvider.future);
  return FileCalDavStore(dirs.support);
}, retry: noRetry);

final class FileCalDavStore implements CalDavStore {
  FileCalDavStore(this.folder);
  final String folder;

  File _file(String name) => File('$folder/$name');

  @override
  Future<String?> read(String name) async {
    try {
      return await _file(name).readAsString();
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> write(String name, String text) async {
    final f = _file(name);
    await f.parent.create(recursive: true);
    await f.writeAsString(text, flush: true);
  }

  @override
  Future<void> delete(String name) async {
    try {
      await _file(name).delete();
    } on FileSystemException {
      // already gone
    }
  }
}

final class MemoryCalDavStore implements CalDavStore {
  final files = <String, String>{};
  @override
  Future<String?> read(String name) async => files[name];
  @override
  Future<void> write(String name, String text) async => files[name] = text;
  @override
  Future<void> delete(String name) async => files.remove(name);
}

const _listFile = 'caldav-accounts.json';

/// The CalDAV accounts on this device, in the order they were added.
final calDavAccountsProvider = AsyncNotifierProvider<CalDavAccounts, List<CalDavAccount>>(
  CalDavAccounts.new,
  retry: noRetry,
);

class CalDavAccounts extends AsyncNotifier<List<CalDavAccount>> {
  @override
  Future<List<CalDavAccount>> build() async {
    final text = await (await ref.watch(calDavStoreProvider.future)).read(_listFile);
    try {
      final json = jsonDecode(text ?? '[]');
      return json is List ? [for (final a in json) ?CalDavAccount.fromJson(a)] : const [];
    } on FormatException {
      return const [];
    }
  }

  /// Signs in to [kind]'s server (or the address [server] typed) as [user] with [password],
  /// finds the account's calendars, then keeps it; null when it worked, else why not, in words.
  Future<String?> add({
    required CalDavKind kind,
    String server = '',
    required String user,
    required String password,
  }) async {
    final address = davServer(kind.server ?? server);
    if (address == null) return 'The server’s address isn’t a web address.';
    if (user.trim().isEmpty || password.isEmpty) return 'Enter a user name and a password.';
    final dav = ref.read(calDavConnectProvider)(user.trim(), password);
    try {
      final home = (await dav.discover(address)).home;
      await dav.calendars(home);
      final list = await future;
      final id = _freshId(list);
      await ref.read(calDavPasswordsProvider).write(id, password);
      final account = CalDavAccount(
        id: id,
        name: switch (kind) {
          CalDavKind.icloud || CalDavKind.fastmail => kind.label,
          _ => address.host,
        },
        kind: kind,
        server: address,
        user: user.trim(),
        home: home,
      );
      await _keep([...list, account]);
      return null;
    } on DavFailure catch (e) {
      return e.status == 401 ? 'The user name or the app password is wrong.' : e.message;
    } on PlatformException {
      return SystemWords.here.keyStoreFailed;
    } on Object {
      return 'The account couldn’t be reached.';
    } finally {
      dav.close();
    }
  }

  /// Account [id] gone from this device: its password and its copy too (the server keeps all).
  Future<void> remove(String id) async {
    final list = await future;
    try {
      await ref.read(calDavPasswordsProvider).delete(id);
    } on PlatformException {
      // A keyring that doesn't answer (Linux): the account goes all the same.
    }
    await (await ref.read(calDavStoreProvider.future)).delete(calDavCopyFile(id));
    await _keep([
      for (final a in list)
        if (a.id != id) a,
    ]);
  }

  Future<void> _keep(List<CalDavAccount> list) async {
    state = AsyncData(list);
    await (await ref.read(
      calDavStoreProvider.future,
    )).write(_listFile, const JsonEncoder.withIndent('  ').convert([for (final a in list) a.toJson()]));
  }

  String _freshId(List<CalDavAccount> list) {
    final taken = {for (final a in list) a.id}, random = math.Random.secure();
    String one() => String.fromCharCodes([
      for (var i = 0; i < 8; i++) 'abcdefghijklmnopqrstuvwxyz0123456789'.codeUnitAt(random.nextInt(36)),
    ]);
    var id = one();
    while (taken.contains(id)) {
      id = one();
    }
    return id;
  }
}

/// Account [id]'s copy of its calendars, in the store.
String calDavCopyFile(String id) => 'caldav/$id.json';
