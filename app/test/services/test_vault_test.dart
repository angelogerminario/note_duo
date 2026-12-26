// The test vault (assets/test_vault and services/test_vault_notes.dart): it ships with the app, and
// its links lead to its files.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/lucide_names.g.dart';
import 'package:note_duo/services/test_vault.dart';

/// Missing on purpose: a link to write a note, a picture not there, what never closes.
const _missing = {'', 'A note that is missing', 'Nothing here.png', 'Test vault'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final today = DateTime(2026, 12, 25);

  test('its links, pictures and boards’ cards lead to files in it', () async {
    final files = testVaultFiles(today, await loadTestVault());
    final names = {
      for (final path in files.keys) ...[path, path.split('/').last],
    };
    for (final MapEntry(key: path, value: bytes) in files.entries) {
      if (path.endsWith('.md')) {
        for (final m in RegExp(r'\[\[([^\]\n]*)\]\]').allMatches(utf8.decode(bytes))) {
          final target = m[1]!.split(RegExp(r'\\?[|]|#')).first;
          if (_missing.contains(target)) continue;
          expect(names, anyOf(contains(target), contains('$target.md')), reason: '$path: $target');
        }
      } else if (path.endsWith('.canvas')) {
        final board = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
        for (final node in (board['nodes']! as List).cast<Map<String, Object?>>()) {
          if (node['type'] == 'file') expect(files, contains(node['file']), reason: path);
        }
      }
    }
  });

  test('its days are around today and none is left as a mark', () async {
    final files = testVaultFiles(today, await loadTestVault());
    for (final MapEntry(key: path, value: bytes) in files.entries) {
      if (!path.endsWith('.md')) continue;
      expect(utf8.decode(bytes), isNot(matches(RegExp(r'\{\{[+-]'))), reason: path);
    }
    expect(utf8.decode(files['Demo/Lists.md']!), contains('- [ ] Tomorrow, high ⏫ 📅 2026-12-26'));
    expect(files, contains('Daily/2026-12-25.md'));
    expect(files.keys.where((p) => p.startsWith('Daily/') && p.endsWith('.md')), hasLength(200));
  });

  test('a note kept with Windows line endings; folder icons that exist', () async {
    final files = await loadTestVault();
    final crlf = utf8.decode(files['Demo/Windows line endings.md']!);
    expect(crlf.split('\n').every((l) => l.isEmpty || l.endsWith('\r')), isTrue);
    expect(lucideIcons.keys, containsAll([for (final look in testVaultLooks.values) look.icon]));
  });

  test('on Windows its notes name Windows’ keys', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final files = await loadTestVault();
    for (final MapEntry(:key, :value) in files.entries) {
      if (key.endsWith('.md') || key.endsWith('.canvas')) {
        expect(utf8.decode(value), isNot(matches(RegExp('[⌘⌥⇧]'))), reason: key);
      }
    }
  });
}
