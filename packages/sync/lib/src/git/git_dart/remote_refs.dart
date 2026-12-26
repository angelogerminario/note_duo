// `git ls-remote` over smart HTTP: one GET of the ref advertisement, protocol version 0 (which
// lists the refs and names HEAD's target in its `symref=` capability). git_dart has no
// ls-remote of its own.
import 'dart:convert';
import 'dart:typed_data';

import 'package:git_dart/git_dart.dart' show GitHttpHeaders, splitCredentials;

import '../git_errors.dart';
import '../git_types.dart';
import 'http_exchange.dart';

const noteDuoUserAgent = 'git/2.45.0 (NoteDuo)';

/// The remote's refs. [client] is the HTTP client to use (default: dart:io).
Future<RemoteRefs> listRemote(String url, {GitCredentials? credentials, GitHttpClientFactory? client}) async =>
    parseAdvertisement(await askRefs(RemoteAddress(url, credentials), 'git-upload-pack', HttpExchange(client: client)));

/// Where a repository answers, and who asks.
final class RemoteAddress {
  factory RemoteAddress(String url, [GitCredentials? credentials]) {
    final split = splitCredentials(url);
    final full = split.url.toString();
    final inUrl = split.credentials;
    return RemoteAddress._(
        full.endsWith('/') ? full.substring(0, full.length - 1) : full,
        credentials ??
            (inUrl != null && inUrl.password.isNotEmpty
                ? GitCredentials(username: inUrl.username, token: inUrl.password)
                : null));
  }
  RemoteAddress._(this.base, GitCredentials? auth)
      : headers = {
          GitHttpHeaders.userAgent: noteDuoUserAgent,
          if (auth != null)
            GitHttpHeaders.authorization: 'Basic ${base64.encode(utf8.encode('${auth.username}:${auth.token}'))}',
        };

  final String base;
  final Map<String, String> headers;
}

/// What [service] (`git-upload-pack`, `git-receive-pack`) says the remote has, on a connection
/// of its own.
Future<Uint8List> askRefs(RemoteAddress remote, String service, HttpExchange exchange) async {
  final http = ExchangeClient(exchange);
  try {
    final response = await http.send(
        method: 'GET', url: Uri.parse('${remote.base}/info/refs?service=$service'), headers: remote.headers);
    return await collect(response.body);
  } on GitException {
    rethrow;
  } on Object catch (e) {
    throw networkError(e);
  } finally {
    http.close();
  }
}

/// What the server says it can do, from the same answer.
Set<String> parseCapabilities(Uint8List data) {
  for (final line in _pktLines(data)) {
    final nul = line?.indexOf('\x00') ?? -1;
    if (nul >= 0) return line!.substring(nul + 1).trim().split(' ').toSet();
  }
  return const {};
}

/// A version-0 advertisement (with or without the `# service=` header).
RemoteRefs parseAdvertisement(Uint8List data) {
  final refs = <String, GitId>{};
  String? headTarget;
  var first = true;
  for (final line in _pktLines(data)) {
    if (line == null || line.startsWith('# service=') || line.startsWith('shallow ')) continue;
    final text = line.endsWith('\n') ? line.substring(0, line.length - 1) : line;
    final nul = text.indexOf('\x00');
    final refPart = nul < 0 ? text : text.substring(0, nul);
    if (first && nul >= 0) {
      for (final capability in text.substring(nul + 1).split(' ')) {
        if (capability.startsWith('symref=HEAD:')) headTarget = capability.substring('symref=HEAD:'.length);
      }
    }
    first = false;
    final space = refPart.indexOf(' ');
    if (space != 40) throw GitProtocolError('bad ref line "$refPart"');
    final id = refPart.substring(0, 40), name = refPart.substring(41);
    if (name == 'capabilities^{}' || name.endsWith('^{}')) continue;
    refs[name] = GitId(id);
  }
  return RemoteRefs(refs, headTarget: headTarget);
}

/// The payloads of [data]'s pkt-lines; null for flush/delimiter packets.
List<String?> _pktLines(Uint8List data) {
  final out = <String?>[];
  var at = 0;
  while (at < data.length) {
    if (at + 4 > data.length) throw const GitProtocolError('truncated pkt-line');
    final length = int.tryParse(ascii.decode(data.sublist(at, at + 4), allowInvalid: true), radix: 16);
    if (length == null) throw const GitProtocolError('bad pkt-line length');
    if (length < 4) {
      out.add(null);
      at += 4;
      continue;
    }
    if (at + length > data.length) throw const GitProtocolError('truncated pkt-line');
    out.add(utf8.decode(data.sublist(at + 4, at + length), allowMalformed: true));
    at += length;
  }
  return out;
}
