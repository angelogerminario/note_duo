// Talking to `git-receive-pack`, the side of a server that takes uploads: what it has, and one
// request that changes refs. Every request has a connection of its own, opened when there is
// something to send: a server closes one that waits (GitHub after 30 seconds), and an upload
// sent into a closed connection was lost without a word (internal 1365).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:git_dart/git_dart.dart' hide parseAdvertisement;

import '../git_errors.dart';
import 'flat_tree.dart';
import 'http_exchange.dart';
import 'remote_refs.dart';

/// `ref` goes `from` (null: it doesn't exist) `to` (null: it is deleted).
typedef RefChange = ({String ref, ObjectId? from, ObjectId? to});

final class ReceivePack {
  ReceivePack(this.remote, this.exchange);
  final RemoteAddress remote;
  final HttpExchange exchange;
  var _capabilities = const <String>{};

  /// Every ref the remote has.
  Future<Map<String, ObjectId>> refs() async {
    final answer = await askRefs(remote, 'git-receive-pack', exchange);
    _capabilities = parseCapabilities(answer);
    return {for (final MapEntry(:key, :value) in parseAdvertisement(answer).refs.entries) key: oid(value)};
  }

  /// Whether it takes an object as its difference from one it has.
  bool get takesDifferences => !_capabilities.contains('no-thin');

  /// Changes [updates] with the objects in [pack] (none when refs are only deleted). Returns
  /// why a ref was refused, for those that were.
  Future<Map<String, String>> send(List<RefChange> updates, {File? pack, void Function(int bytes)? onSent}) async {
    final wanted = {
      for (final c in const ['report-status', 'side-band-64k', 'quiet'])
        if (_capabilities.contains(c)) c,
      if (_capabilities.any((c) => c.startsWith('agent='))) 'agent=${noteDuoUserAgent.split(' ').first}',
    };
    final head = BytesBuilder();
    for (final (i, u) in updates.indexed) {
      final line = '${(u.from ?? ObjectId.zero).hex} ${(u.to ?? ObjectId.zero).hex} ${u.ref}';
      head.add(PktLine.text(i == 0 ? '$line\x00 ${wanted.join(' ')}' : line).encode());
    }
    head.add(PktLine.flush.encode());

    final http = ExchangeClient(exchange);
    final Uint8List answer;
    try {
      final response = await http.upload(
        url: Uri.parse('${remote.base}/git-receive-pack'),
        headers: {
          ...remote.headers,
          GitHttpHeaders.contentType: 'application/x-git-receive-pack-request',
          GitHttpHeaders.accept: 'application/x-git-receive-pack-result',
        },
        body: UploadBody(head.takeBytes(), pack),
        onSent: onSent,
      );
      answer = await collect(response.body);
    } on GitException {
      rethrow;
    } on FileSystemException {
      rethrow;
    } on Object catch (e) {
      throw networkError(e);
    } finally {
      http.close();
    }
    if (!wanted.contains('report-status')) return const {};
    return parseReport(answer, banded: wanted.contains('side-band-64k'));
  }
}

/// The server's report on an upload: the refs it refused and why. What its hooks said in the
/// meantime (GitHub's "this exceeds GitHub's file size limit…") is the better reason.
Map<String, String> parseReport(Uint8List answer, {required bool banded}) {
  final said = StringBuffer();
  var report = answer;
  if (banded) {
    final inner = BytesBuilder();
    for (final reader = PktLineReader(answer); reader.hasMore;) {
      final packet = reader.next();
      if (packet == null || packet.payload.isEmpty) continue;
      final data = Uint8List.sublistView(packet.payload, 1);
      switch (packet.payload.first) {
        case 1:
          inner.add(data);
        case 2:
          said.write(utf8.decode(data, allowMalformed: true));
        default:
          throw GitPushRejected(utf8.decode(data, allowMalformed: true).trim());
      }
    }
    report = inner.takeBytes();
  }
  final errors = [
    for (final line in const LineSplitter().convert('$said'))
      if (line.trim().toLowerCase().startsWith('error:')) line.trim().substring('error:'.length).trim(),
  ].where((line) => line.isNotEmpty).take(4).join(' ');
  final refused = <String, String>{};
  var heard = false;
  for (final reader = PktLineReader(report); reader.hasMore;) {
    final line = reader.next()?.text.trimRight() ?? '';
    if (line.startsWith('unpack ')) {
      heard = true;
      if (line != 'unpack ok') throw GitPushRejected(errors.isEmpty ? line : errors);
    } else if (line.startsWith('ng ')) {
      final [_, ref, ...reason] = line.split(' ');
      refused[ref] = errors.isEmpty ? reason.join(' ') : errors;
    }
  }
  // Cut off before it said how it went.
  if (!heard) throw const GitNetworkError('The server didn’t say whether the upload arrived');
  return refused;
}
