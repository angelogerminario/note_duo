import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

/// A vault on one file system, plus a way to change files behind its back ("another app").
abstract class TestVault {
  Vault get vault;
  FileSystem get fs;
  String get label;
  bool get hasCreationDates;

  Future<void> externalWriteBytes(String path, List<int> bytes);
  Future<void> externalWrite(String path, String text) => externalWriteBytes(path, utf8.encode(text));
  Future<bool> fileExists(String path);
  Future<String> rawRead(String path);
  Future<void> externalDelete(String path);
  Future<void> externalMove(String from, String to);

  /// Names in a folder as the file system has them.
  Future<List<String>> rawNames(String folder);
  Future<void> dispose();

  VaultPath p(String s) => VaultPath(s);
}

final class MemoryTestVault extends TestVault {
  MemoryTestVault({Duration pollInterval = const Duration(seconds: 60)}) {
    vault = Vault(memory, pollInterval: pollInterval);
  }

  final memory = MemoryFileSystem(caseInsensitive: true);
  @override
  late final Vault vault;
  @override
  FileSystem get fs => memory;
  @override
  String get label => 'memory';
  @override
  bool get hasCreationDates => true;

  String _parent(String path) => path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : '';

  @override
  Future<void> externalWriteBytes(String path, List<int> bytes) async {
    await memory.createFolder(_parent(path));
    await memory.write(path, Uint8List.fromList(bytes));
  }

  @override
  Future<bool> fileExists(String path) async => await memory.stat(path) != null;
  @override
  Future<String> rawRead(String path) async => utf8.decode(await memory.read(path));
  @override
  Future<void> externalDelete(String path) => memory.delete(path);
  @override
  Future<void> externalMove(String from, String to) => memory.move(from, to);
  @override
  Future<List<String>> rawNames(String folder) async =>
      [for (final e in await memory.list(folder)) e.name];
  @override
  Future<void> dispose() => vault.close();
}

final class IoTestVault extends TestVault {
  IoTestVault({Duration pollInterval = const Duration(seconds: 60)})
      : dir = Directory.systemTemp.createTempSync('vault_test_') {
    vault = Vault(IoFileSystem(dir.path, flush: false), pollInterval: pollInterval);
  }

  final Directory dir;
  @override
  late final Vault vault;
  @override
  FileSystem get fs => vault.fs;
  @override
  String get label => 'dart:io';
  @override
  bool get hasCreationDates => false;

  String abs(String path) => '${dir.path}/$path';

  @override
  Future<void> externalWriteBytes(String path, List<int> bytes) async {
    final f = File(abs(path));
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes);
  }

  @override
  Future<bool> fileExists(String path) async =>
      await FileSystemEntity.type(abs(path)) != FileSystemEntityType.notFound;
  @override
  Future<String> rawRead(String path) => File(abs(path)).readAsString();
  @override
  Future<void> externalDelete(String path) => File(abs(path)).delete();
  @override
  Future<void> externalMove(String from, String to) => File(abs(from)).rename(abs(to));
  @override
  Future<List<String>> rawNames(String folder) async => [
        await for (final e in Directory(abs(folder)).list()) e.path.substring(e.path.lastIndexOf('/') + 1),
      ];
  @override
  Future<void> dispose() async {
    await vault.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  }
}

typedef MakeVault = TestVault Function({Duration pollInterval});

/// Runs [body] once per file system: in memory and on disk (dart:io, a temp folder).
void onEachFileSystem(void Function(MakeVault make) body) {
  for (final (name, MakeVault make) in [
    ('memory', ({Duration pollInterval = const Duration(seconds: 60)}) =>
        MemoryTestVault(pollInterval: pollInterval)),
    ('dart:io', ({Duration pollInterval = const Duration(seconds: 60)}) =>
        IoTestVault(pollInterval: pollInterval)),
  ]) {
    group(name, () => body(({Duration pollInterval = const Duration(seconds: 60)}) {
          final t = make(pollInterval: pollInterval);
          addTearDown(t.dispose);
          return t;
        }));
  }
}

/// Collects every change a vault reports.
final class ChangeLog {
  ChangeLog(Stream<VaultChange> stream) {
    _sub = stream.listen(events.add);
  }

  final events = <VaultChange>[];
  late final StreamSubscription<VaultChange> _sub;

  /// Waits until [condition] holds or [timeout] passes; whether it holds.
  Future<bool> waitFor(bool Function(List<VaultChange>) condition,
      {Duration timeout = const Duration(seconds: 5)}) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (condition(events)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return condition(events);
  }

  Future<void> stop() => _sub.cancel();
}

Matcher throwsVault(VaultException e) => throwsA(equals(e));
