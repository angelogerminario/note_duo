import 'vault_path.dart';

/// [path] under [root] as the disk spells it, for a disk that tells `é` in one character from `e` and
/// its accent (Windows, Linux, Android): each part that isn't there as asked is looked for by its NFC form.
/// What isn't there in any spelling stays as asked.
Future<String> spelledOnDisk(
  String root,
  String path, {
  required Future<bool> Function(String path) exists,
  required Future<List<String>> Function(String folder) names,
}) async {
  final asked = '$root/$path';
  if (path.codeUnits.every((c) => c < 0x80) || await exists(asked)) return asked;
  var found = root;
  final parts = path.split('/');
  for (var i = 0; i < parts.length; i++) {
    var next = '$found/${parts[i]}';
    if (!await exists(next)) {
      final key = nfc(parts[i]);
      final other = (await names(found)).where((name) => nfc(name) == key).firstOrNull;
      if (other == null) return [found, ...parts.skip(i)].join('/');
      next = '$found/$other';
    }
    found = next;
  }
  return found;
}
