import 'dart:convert';
import 'dart:io';

import 'package:duo_ui/duo_ui.dart' show keysInWords;
import 'package:flutter/services.dart';
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart' show addDays, isoDay;
import 'package:vault/vault.dart' show FolderLook, prettyJson;

import 'test_vault_notes.dart';

/// The test vault's files as bundled (`app/assets/test_vault/`): path in the vault → bytes. Keys
/// in its texts are written with the Mac's; on Windows and Linux they are those systems'.
Future<Map<String, Uint8List>> loadTestVault([AssetBundle? bundle]) async {
  final assets = bundle ?? rootBundle;
  const prefix = 'assets/test_vault/';
  final manifest = await AssetManifest.loadFromAssetBundle(assets);
  return {
    for (final key in manifest.listAssets().where((k) => k.startsWith(prefix)))
      key.substring(prefix.length): await _bytes(assets, key),
  };
}

Future<Uint8List> _bytes(AssetBundle assets, String key) async {
  final data = await assets.load(key);
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  return _isText(key) ? utf8.encode(keysInWords(utf8.decode(bytes))) : bytes;
}

bool _isText(String path) => path.endsWith('.md') || path.endsWith('.canvas');

/// Its folders' icons and colours.
const testVaultLooks = {
  'Daily': FolderLook(icon: 'sun', color: 'yellow'),
  'Demo': FolderLook(icon: 'flask-conical', color: 'purple'),
  'Demo/Files': FolderLook(icon: 'paperclip', color: 'gray'),
  'Projects': FolderLook(icon: 'rocket', color: 'blue'),
  'Recipes': FolderLook(icon: 'chef-hat', color: 'orange'),
  'Travel': FolderLook(icon: 'plane', color: 'teal'),
};

/// Every file of the test vault around [today], the hidden ones too: the [bundled] files, a
/// `{{+3}}` in them the day three days on; notes with odd names; 200 daily notes; `planner`'s
/// to-dos and calendars; the folders' looks. The trash is [writeTestVault]'s.
Map<String, List<int>> testVaultFiles(DateTime today, Map<String, Uint8List> bundled) => {
  for (final MapEntry(:key, :value) in bundled.entries)
    key: _isText(key) ? utf8.encode(withDays(utf8.decode(value), today)) : value,
  for (final MapEntry(:key, :value) in {
    ...oddNotes,
    ...dailyNotes(today),
    ...mockPlannerFiles(today),
  }.entries)
    key: utf8.encode(value),
  for (final MapEntry(:key, :value) in testVaultLooks.entries)
    '$key/${FolderLook.fileName}': utf8.encode(prettyJson(value.toJson())),
};

/// [text] with each `{{+3}}` or `{{-1}}` as that many days from [today].
String withDays(String text, DateTime today) =>
    text.replaceAllMapped(RegExp(r'\{\{([+-]\d+)\}\}'), (m) => isoDay(addDays(today, int.parse(m[1]!))));

/// What was open last, the latest first: a mix for Home's Recent.
List<String> _recent(DateTime today) => [
  'Daily/${isoDay(today)}.md',
  'Projects/Duo/Duo launch.md',
  'Travel/Lisbon.md',
  'Demo/Board.canvas',
  'Study/Spanish.md',
  'Demo/Files/Report.pdf',
  'Recipes/Tomato pasta.md',
  'Projects/Duo/Launch board.md',
];

/// Writes the test vault into [root], a new folder: [testVaultFiles], their dates spread over the
/// last weeks, and two notes in the trash.
void writeTestVault(String root, DateTime now, Map<String, Uint8List> bundled) {
  final today = DateTime(now.year, now.month, now.day);
  final recent = _recent(today);
  final day = RegExp(r'^Daily/(\d{4}-\d\d-\d\d)\.md$');
  var others = 0;
  void write(String path, List<int> bytes, DateTime modified) => File('$root/$path')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes)
    ..setLastModifiedSync(modified);
  testVaultFiles(today, bundled).forEach((path, bytes) {
    final place = recent.indexOf(path);
    final daily = day.firstMatch(path)?[1];
    write(path, bytes, switch ((place, daily)) {
      (>= 0, _) => now.subtract(Duration(minutes: 1 + place * 20)),
      (_, final d?) => DateTime.parse('$d 20:00'),
      _ => now.subtract(Duration(hours: 30 + 5 * others++)),
    });
  });
  final items = <String, Object?>{};
  for (final (days, from, text) in trashedNotes) {
    final name = from.split('/').last;
    final modified = addDays(today, -days - 7);
    write('.trash/$name', utf8.encode(text), modified);
    items[name] = {
      'from': from,
      'deleted': addDays(today, -days).toUtc().toIso8601String(),
      'modified': modified.toUtc().toIso8601String(),
    };
  }
  write('.trash/.noteduo-trash.json', utf8.encode(prettyJson({'version': 1, 'items': items})), now);
}
