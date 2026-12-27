// What an update's archive may call its files. Ours are plain ASCII: Flutter writes its assets' names
// percent-encoded.
final _plain = RegExp(r'^[\x20-\x7e]+$');
final _refused = RegExp(r'[<>:"|?*\\]');
final _device = RegExp(r'^(con|prn|aux|nul|com\d|lpt\d|conin\$|conout\$)(\.|$)', caseSensitive: false);

/// Why [name] can't be a file's path inside the app's folder, on any system; null when it can.
String? unsafeName(String name) {
  if (name.isEmpty || name.length > 400) return 'no usable name';
  if (!_plain.hasMatch(name) || _refused.hasMatch(name)) return 'characters it may not have';
  for (final part in name.split('/')) {
    if (part.isEmpty || part == '.' || part == '..') return 'a way out of its folder';
    // Windows drops them, so two names would be one file.
    if (part.endsWith('.') || part.endsWith(' ') || part.startsWith(' ')) return 'a dot or space at an end';
    if (_device.hasMatch(part)) return 'a device’s name';
  }
  return null;
}
