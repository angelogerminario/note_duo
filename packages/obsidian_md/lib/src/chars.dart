// UTF-16 code unit classes shared by the block splitter, the inline parser and metadata.

const int tab = 0x09,
    lf = 0x0A,
    cr = 0x0D,
    space = 0x20,
    bang = 0x21,
    dquote = 0x22,
    hash = 0x23,
    dollar = 0x24,
    percent = 0x25,
    amp = 0x26,
    squote = 0x27,
    lparen = 0x28,
    rparen = 0x29,
    star = 0x2A,
    plus = 0x2B,
    comma = 0x2C,
    minus = 0x2D,
    dot = 0x2E,
    slash = 0x2F,
    colon = 0x3A,
    semicolon = 0x3B,
    lt = 0x3C,
    equals = 0x3D,
    gt = 0x3E,
    question = 0x3F,
    atSign = 0x40,
    lbracket = 0x5B,
    backslash = 0x5C,
    rbracket = 0x5D,
    caret = 0x5E,
    underscore = 0x5F,
    backtick = 0x60,
    pipe = 0x7C,
    tilde = 0x7E;

bool isSpaceOrTab(int c) => c == space || c == tab;

bool isDigit(int c) => c >= 0x30 && c <= 0x39;

bool isAsciiLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool isAsciiPunct(int c) =>
    (c >= 0x21 && c <= 0x2F) ||
    (c >= 0x3A && c <= 0x40) ||
    (c >= 0x5B && c <= 0x60) ||
    (c >= 0x7B && c <= 0x7E);

/// Unicode whitespace for flanking rules (CommonMark), plus line breaks.
bool isWhitespace(int c) =>
    c == space ||
    c == tab ||
    c == lf ||
    c == cr ||
    c == 0x0C ||
    c == 0xA0 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000;

final _unicodePunct = RegExp(r'[\p{P}\p{S}]', unicode: true);

/// Unicode punctuation for emphasis flanking, CommonMark 0.31's: punctuation and symbols (`£`,
/// `€`, an emoji). [c] is a code point (`codePointBefore`); a lone surrogate is none.
bool isPunctuation(int c) {
  if (c < 0x80) return isAsciiPunct(c);
  if (c >= 0xD800 && c <= 0xDFFF) return false;
  return _unicodePunct.hasMatch(String.fromCharCode(c));
}

/// The code point ending at [i] - 1 in [s] (a surrogate pair's whole), not before [lo].
int codePointBefore(String s, int i, int lo) {
  final c = s.codeUnitAt(i - 1);
  if (isTrailSurrogate(c) && i - 2 >= lo && isLeadSurrogate(s.codeUnitAt(i - 2))) {
    return 0x10000 + ((s.codeUnitAt(i - 2) - 0xD800) << 10) + (c - 0xDC00);
  }
  return c;
}

/// The code point starting at [i] in [s] (a surrogate pair's whole), not past [hi].
int codePointAt(String s, int i, int hi) {
  final c = s.codeUnitAt(i);
  if (isLeadSurrogate(c) && i + 1 < hi && isTrailSurrogate(s.codeUnitAt(i + 1))) {
    return 0x10000 + ((c - 0xD800) << 10) + (s.codeUnitAt(i + 1) - 0xDC00);
  }
  return c;
}

bool isLeadSurrogate(int c) => c >= 0xD800 && c <= 0xDBFF;

bool isTrailSurrogate(int c) => c >= 0xDC00 && c <= 0xDFFF;

/// Width of leading whitespace in columns (tab stops every 4).
int columnsOf(String whitespace) {
  var columns = 0;
  for (final unit in whitespace.codeUnits) {
    columns = unit == tab ? (columns ~/ 4 + 1) * 4 : columns + 1;
  }
  return columns;
}

/// Index of the first character at or after [i] that isn't a space or tab, before [end].
int skipSpaces(String s, int i, [int? end]) {
  final e = end ?? s.length;
  while (i < e && isSpaceOrTab(s.codeUnitAt(i))) {
    i++;
  }
  return i;
}

/// [end] moved back over trailing spaces and tabs, not before [start].
int trimEnd(String s, int start, int end) {
  while (end > start && isSpaceOrTab(s.codeUnitAt(end - 1))) {
    end--;
  }
  return end;
}
