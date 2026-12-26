import 'package:xterm/src/core/cell.dart';

/// Characters made of more than one code point (a letter and its accents, an
/// emoji and its variation mark). A cell has room for one number: the pair gets
/// one of its own, past Unicode's last ([_first]), the same every time.
abstract final class Graphemes {
  static const _first = 0x110000;

  static const _last = CellContent.codepointMask;

  static final _texts = <String>[];

  static final _codes = <String, int>{};

  /// [code] (a cell's) with [mark] after it; [code] alone once every number is
  /// taken, or when the cell holds an unreasonable pile of marks.
  static int join(int code, int mark) {
    final text = textOf(code) + String.fromCharCode(mark);
    if (text.length > 32) return code;
    final known = _codes[text];
    if (known != null) return known;
    final next = _first + _texts.length;
    if (next > _last) return code;
    _texts.add(text);
    return _codes[text] = next;
  }

  /// What a cell's [code] shows.
  static String textOf(int code) =>
      code < _first ? String.fromCharCode(code) : _texts[code - _first];
}
