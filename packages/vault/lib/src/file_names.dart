import 'vault_path.dart';

final _spaces = RegExp(r'\s+', unicode: true);
final _control = RegExp(r'\p{Cc}', unicode: true);
final _edgeDots = RegExp(r'^\.+|\.+$');
final _spaceBeforeExtension = RegExp(r' \.(?=[^.]*$)');

/// The longest name [cleanFileName] gives, in UTF-16 code units.
const cleanFileNameLimit = 200;

/// A name typed by the user (a title, a rename, a dropped file) as a valid file name: the
/// characters that are invalid in names or break wikilinks ([forbiddenNameCharacters]) and
/// control characters become spaces, runs of whitespace one space, no space at either end,
/// at most [cleanFileNameLimit] code units (never half a surrogate pair). Without
/// [keepExtension] dots at either end go too (a title, a folder name). Empty when nothing is
/// left: the caller decides (a default name or an error).
String cleanFileName(String raw, {bool keepExtension = false}) {
  final out = StringBuffer();
  for (final rune in raw.runes) {
    final c = String.fromCharCode(rune);
    out.write(forbiddenNameCharacters.contains(c) || _control.hasMatch(c) ? ' ' : c);
  }
  var name = out.toString().replaceAll(_spaces, ' ').trim();
  if (keepExtension) {
    // `photo .png`: the stem can't end with a space either.
    name = name.replaceFirst(_spaceBeforeExtension, '.');
  } else {
    // Dots and spaces alternate at the ends (`. a .`): strip both until stable.
    String previous;
    do {
      previous = name;
      name = name.replaceAll(_edgeDots, '').trim();
    } while (name != previous);
  }
  if (name.length > cleanFileNameLimit) {
    var end = cleanFileNameLimit;
    final last = name.codeUnitAt(end - 1);
    if (last >= 0xD800 && last <= 0xDBFF) end--; // a lead surrogate: keep the pair whole
    name = name.substring(0, end).trimRight();
  }
  return name;
}
