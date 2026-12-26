// A pack written to a file, one object at a time: an upload never holds more than one file in
// memory, and is ready to the last byte before a connection is opened for it.
import 'dart:io' as io;
import 'dart:io' show File, RawZLibFilter;
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:git_dart/git_dart.dart';

import 'outgoing.dart';

/// Objects past this size are sent whole: looking for what changed in them takes longer than it
/// saves (git's own limit is the same idea, at 512 MB).
const _largestDelta = 4 << 20;

/// How many differences may stand on each other (git's own limit): what reads the last one reads
/// them all.
const _longestChain = 50;

/// A pack growing in [file]. Used once: [add], then [close].
final class PackOnDisk {
  PackOnDisk(this._git, this.file) : _out = file.openSync(mode: io.FileMode.write) {
    _out.writeFromSync(_header());
  }
  final Repository _git;
  final File file;
  final io.RandomAccessFile _out;
  final _chains = <ObjectId, int>{};
  final _busy = Stopwatch()..start();
  var _count = 0;

  /// Bytes so far.
  int get length => _length;
  int _length = 12;

  /// Adds [object], as its difference from what was before when [smaller]. Lets other work of
  /// this isolate through now and then.
  Future<void> add(OutgoingObject object, {bool smaller = true}) async {
    final content = _read(_git, object.id);
    final delta = smaller ? _delta(_git, object, content, _chains) : null;
    if (delta != null) {
      _chains[object.id] = (_chains[object.before] ?? 0) + 1;
      _write(_entryHeader(7, delta.length));
      _write(object.before!.bytes);
    } else {
      _write(_entryHeader(_kinds[object.kind]!, content.length));
    }
    _deflate(delta ?? content, _write);
    _count++;
    if (_busy.elapsedMilliseconds > 50) {
      await Future<void>.delayed(Duration.zero);
      _busy.reset();
    }
  }

  void _write(List<int> bytes) {
    _out.writeFromSync(bytes);
    _length += bytes.length;
  }

  Uint8List _header() => (ByteData(12)
        ..setUint32(0, 0x5041434b) // PACK
        ..setUint32(4, 2)
        ..setUint32(8, _count))
      .buffer
      .asUint8List();

  /// Writes how many objects there are, and the checksum.
  Future<void> close() async {
    _out
      ..setPositionSync(0)
      ..writeFromSync(_header())
      ..flushSync();
    final hash = await sha1.bind(file.openRead()).first;
    _out
      ..setPositionSync(_length)
      ..writeFromSync(hash.bytes)
      ..closeSync();
  }
}

const _kinds = {ObjectKind.commit: 1, ObjectKind.tree: 2, ObjectKind.blob: 3, ObjectKind.tag: 4};

Uint8List _read(Repository git, ObjectId id) =>
    git.objects.readRaw(id)?.content ?? (throw MissingObjectException(id));

/// [object] as its difference from what was there before, when that is clearly smaller.
Uint8List? _delta(Repository git, OutgoingObject object, Uint8List content, Map<ObjectId, int> chains) {
  final before = object.before;
  if (before == null || content.length < 128 || content.length > _largestDelta || _isEncrypted(content)) return null;
  if ((chains[before] ?? 0) >= _longestChain) return null;
  final stat = git.objects.statObject(before);
  if (stat == null || stat.kind != object.kind || stat.size > _largestDelta) return null;
  final base = _read(git, before);
  // Text shrinks to a third on its own: a difference larger than that saves nothing.
  return _isEncrypted(base) ? null : encodeDelta(DeltaIndex(base), content, limit: content.length ~/ 3);
}

/// git-crypt's files: nothing of one version is left in the next.
bool _isEncrypted(Uint8List data) => data.length > 9 && data[0] == 0 && data[1] == 0x47 && data[8] == 0x54 && data[9] == 0;

Uint8List _entryHeader(int type, int size) {
  final out = BytesBuilder();
  var byte = type << 4 | size & 15;
  for (size >>= 4; size > 0; size >>= 7) {
    out.addByte(byte | 0x80);
    byte = size & 0x7f;
  }
  out.addByte(byte);
  return out.takeBytes();
}

void _deflate(Uint8List data, void Function(List<int>) add) {
  const step = 1 << 20;
  final filter = RawZLibFilter.deflateFilter();
  for (var at = 0; at == 0 || at < data.length; at += step) {
    filter.process(data, at, min(at + step, data.length));
    for (var out = filter.processed(flush: false); out != null; out = filter.processed(flush: false)) {
      add(out);
    }
  }
  for (var out = filter.processed(end: true); out != null; out = filter.processed(end: true)) {
    add(out);
  }
}
