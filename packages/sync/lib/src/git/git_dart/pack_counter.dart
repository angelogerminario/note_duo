// How far a download is, as git counts it: a pack says at its start how many objects it holds,
// and each one's end shows as the bytes arrive. Nothing says how long an object is packed, so its
// deflate stream is followed symbol by symbol, without unpacking it (no output is kept).
import 'dart:typed_data';

/// Follows a fetch's answer (pkt-lines, the pack in side-band 1) as it arrives.
final class PackCounter {
  final _pack = _PackScanner();
  final _length = <int>[];
  int _left = 0;
  bool _bandNext = false, _inPack = false, _raw = false, _lost = false;

  /// The pack has begun: before it come the answer's other sections (refs, what both have).
  bool get started => _pack.started;

  /// The share of the pack's objects that has arrived; null while unknown.
  double? get fraction => switch (_pack.total) {
        final total? when total > 0 => _pack.done / total,
        _ => null,
      };

  void add(List<int> chunk) {
    final data = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    var at = 0;
    while (at < data.length && !_lost) {
      if (_raw) return _pack.add(data, at, data.length);
      if (_left == 0) {
        _length.add(data[at++]);
        if (_length.length == 4) _begin();
        continue;
      }
      if (_bandNext) {
        _inPack = data[at++] == 1;
        _bandNext = false;
        _left--;
        continue;
      }
      final end = at + _left < data.length ? at + _left : data.length;
      if (_inPack) _pack.add(data, at, end);
      _left -= end - at;
      at = end;
    }
  }

  /// Four characters read: a pkt-line's length, or the pack itself (a server without side-bands).
  void _begin() {
    final text = String.fromCharCodes(_length);
    if (text == 'PACK') {
      _raw = true;
      _pack.add(Uint8List.fromList(_length), 0, 4);
    } else if (int.tryParse(text, radix: 16) case final length?) {
      _left = length > 4 ? length - 4 : 0; // 0000, 0001 and 0002 have nothing after them
      _bandNext = _left > 0;
    } else {
      _lost = true;
    }
    _length.clear();
  }
}

enum _At { signature, object, size, offset, base, zlib, block, stored, storedBytes, lengths, symbols, checksum, end }

/// Counts a pack's objects from its bytes, in pieces of any size. What it can't follow ends the
/// counting ([total] goes back to null), never the download.
final class _PackScanner {
  int? total;
  int done = 0;
  bool started = false;

  _At _at = _At.signature;

  // The bits read ahead, lowest first.
  int _hold = 0, _bits = 0;
  late Uint8List _data;
  int _next = 0, _end = 0;

  int _word = 0, _left = 0;
  bool _deltaBase = false, _deltaOffset = false, _last = false;
  _Code _literals = _Code.fixedLiterals, _distances = _Code.fixedDistances;

  void add(Uint8List data, int start, int end) {
    _data = data;
    _next = start;
    _end = end;
    if (end > start) started = true;
    try {
      while (_at != _At.end && _step()) {}
    } on FormatException {
      _at = _At.end;
      total = null;
    }
  }

  /// Fills the bits read ahead; whether there are [n] (at most 49).
  bool _has(int n) {
    while (_bits <= 48 && _next < _end) {
      _hold |= _data[_next++] << _bits;
      _bits += 8;
    }
    return _bits >= n;
  }

  int _take(int n) {
    final value = _hold & ((1 << n) - 1);
    _hold >>>= n;
    _bits -= n;
    return value;
  }

  /// One step; false when it needs more bytes. A pack ends with a 20-byte checksum, so asking for
  /// a few bytes more than a step uses never waits for bytes that don't come.
  bool _step() {
    switch (_at) {
      case _At.signature:
        if (!_has(32)) return false;
        final word = _take(8) << 24 | _take(8) << 16 | _take(8) << 8 | _take(8);
        if (_word == 0 && word != 0x5041434b) throw const FormatException('no pack');
        if (++_word == 3) {
          total = word;
          _at = word == 0 ? _At.end : _At.object;
        }
      case _At.object:
        if (!_has(8)) return false;
        final byte = _take(8);
        _deltaOffset = byte >> 4 & 7 == 6;
        _deltaBase = byte >> 4 & 7 == 7;
        _at = byte & 0x80 != 0 ? _At.size : _afterSize;
      case _At.size:
        if (!_has(8)) return false;
        if (_take(8) & 0x80 == 0) _at = _afterSize;
      case _At.offset:
        if (!_has(8)) return false;
        if (_take(8) & 0x80 == 0) _at = _At.zlib;
      case _At.base:
        if (!_skip()) return false;
        _at = _At.zlib;
      case _At.zlib:
        if (!_has(16)) return false;
        final method = _take(8), flags = _take(8);
        if (method & 15 != 8 || flags & 0x20 != 0 || (method << 8 | flags) % 31 != 0) {
          throw const FormatException('no zlib stream');
        }
        _at = _At.block;
      case _At.block:
        if (!_has(3)) return false;
        _last = _take(1) == 1;
        switch (_take(2)) {
          case 0:
            _take(_bits & 7);
            _at = _At.stored;
          case 1:
            _literals = _Code.fixedLiterals;
            _distances = _Code.fixedDistances;
            _at = _At.symbols;
          case 2:
            _header = null;
            _at = _At.lengths;
          default:
            throw const FormatException('no deflate block');
        }
      case _At.stored:
        if (!_has(32)) return false;
        _left = _take(16);
        if (_left ^ _take(16) != 0xffff) throw const FormatException('a stored block’s length');
        _at = _At.storedBytes;
      case _At.storedBytes:
        if (!_skip()) return false;
        _at = _afterBlock;
      case _At.lengths:
        return _readLengths();
      case _At.symbols:
        return _readSymbols();
      case _At.checksum:
        if (!_has(32)) return false;
        _take(32);
        _at = ++done == total ? _At.end : _At.object;
      case _At.end:
        return false;
    }
    return true;
  }

  _At get _afterSize {
    _left = 20;
    return _deltaOffset ? _At.offset : _deltaBase ? _At.base : _At.zlib;
  }

  _At get _afterBlock {
    if (!_last) return _At.block;
    _take(_bits & 7);
    return _At.checksum;
  }

  /// Steps over [_left] bytes, those read ahead first.
  bool _skip() {
    while (_left > 0 && _bits >= 8) {
      _take(8);
      _left--;
    }
    final n = _left < _end - _next ? _left : _end - _next;
    _next += n;
    return (_left -= n) == 0;
  }

  // A block with codes of its own: their lengths first, packed with a small code.
  ({int literals, int distances, int lengths})? _header;
  final _lengths = Uint8List(320);
  int _read = 0;
  _Code? _lengthCode;

  bool _readLengths() {
    if (!_has(48)) return false;
    final header = _header;
    if (header == null) {
      _header = (literals: _take(5) + 257, distances: _take(5) + 1, lengths: _take(4) + 4);
      _lengths.fillRange(0, _lengths.length, 0);
      _lengthCode = null;
      _read = 0;
      return true;
    }
    final code = _lengthCode;
    if (code == null) {
      const order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
      _lengths[order[_read++]] = _take(3);
      if (_read == header.lengths) {
        _lengthCode = _Code(_lengths, 0, 19);
        _lengths.fillRange(0, 19, 0);
        _read = 0;
      }
      return true;
    }
    final entry = code.read(_hold);
    _take(entry & 15);
    final symbol = entry >> 4;
    final (value, times) = switch (symbol) {
      < 16 => (symbol, 1),
      16 => (_read == 0 ? throw const FormatException('nothing to repeat') : _lengths[_read - 1], 3 + _take(2)),
      17 => (0, 3 + _take(3)),
      _ => (0, 11 + _take(7)),
    };
    final all = header.literals + header.distances;
    if (_read + times > all) throw const FormatException('too many lengths');
    _lengths.fillRange(_read, _read += times, value);
    if (_read == all) {
      _literals = _Code(_lengths, 0, header.literals);
      _distances = _Code(_lengths, header.literals, all);
      _at = _At.symbols;
    }
    return true;
  }

  /// The packed text itself: letters, and copies (a length and a distance) to step over.
  bool _readSymbols() {
    var hold = _hold, bits = _bits, next = _next;
    final data = _data, end = _end, literals = _literals, distances = _distances;
    while (true) {
      while (bits <= 48 && next < end) {
        hold |= data[next++] << bits;
        bits += 8;
      }
      final enough = bits >= 48; // the longest copy: 15 + 5 + 15 + 13
      final entry = enough ? literals.read(hold) : 0;
      final symbol = entry >> 4;
      if (!enough || symbol == 256) {
        _hold = hold >>> (entry & 15);
        _bits = bits - (entry & 15);
        _next = next;
        if (enough) _at = _afterBlock;
        return enough;
      }
      hold >>>= entry & 15;
      bits -= entry & 15;
      if (symbol < 256) continue;
      if (symbol > 285) throw const FormatException('no such length');
      final more = symbol < 265 || symbol == 285 ? 0 : (symbol - 261) >> 2;
      hold >>>= more;
      bits -= more;
      final copy = distances.read(hold);
      final distance = copy >> 4;
      if (distance > 29) throw const FormatException('no such distance');
      final used = (copy & 15) + (distance < 4 ? 0 : (distance - 2) >> 1);
      hold >>>= used;
      bits -= used;
    }
  }
}

/// A Huffman code from its lengths (RFC 1951): the short codes looked up, the others walked.
final class _Code {
  _Code(Uint8List lengths, int start, int end) {
    for (var i = start; i < end; i++) {
      _counts[lengths[i]]++;
    }
    _counts[0] = 0;
    final offsets = Uint16List(17), codes = Uint16List(17);
    for (var n = 1; n < 16; n++) {
      offsets[n + 1] = offsets[n] + _counts[n];
      codes[n + 1] = codes[n] + _counts[n] << 1;
    }
    _symbols = Uint16List(end - start);
    for (var i = start; i < end; i++) {
      final length = lengths[i];
      if (length == 0) continue;
      _symbols[offsets[length]++] = i - start;
      var code = codes[length]++;
      if (length > _short) continue;
      var reversed = 0;
      for (var n = 0; n < length; n++, code >>= 1) {
        reversed = reversed << 1 | code & 1;
      }
      for (var at = reversed; at < 1 << _short; at += 1 << length) {
        _table[at] = (i - start) << 4 | length;
      }
    }
  }

  static const _short = 9;
  final _table = Uint16List(1 << _short);
  final _counts = Uint16List(16);
  late final Uint16List _symbols;

  static final fixedLiterals = _Code(
    Uint8List(288)
      ..fillRange(0, 144, 8)
      ..fillRange(144, 256, 9)
      ..fillRange(256, 280, 7)
      ..fillRange(280, 288, 8),
    0,
    288,
  );
  static final fixedDistances = _Code(Uint8List(32)..fillRange(0, 32, 5), 0, 32);

  /// The symbol at the start of [bits] and its length: `symbol << 4 | length`.
  int read(int bits) {
    final entry = _table[bits & (1 << _short) - 1];
    if (entry != 0) return entry;
    var code = 0, first = 0, index = 0;
    for (var length = 1; length < 16; length++) {
      code |= bits & 1;
      bits >>= 1;
      final count = _counts[length];
      if (code - first < count) return _symbols[index + code - first] << 4 | length;
      index += count;
      first = first + count << 1;
      code <<= 1;
    }
    throw const FormatException('no such code');
  }
}
