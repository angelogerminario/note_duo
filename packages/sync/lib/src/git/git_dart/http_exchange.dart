// Smart HTTP for git_dart through our client: statuses become GitExceptions (with
// Retry-After), a server that doesn't speak git is reported as such, connection failures are
// mapped, and how far a download or an upload is gets reported.
// git_dart takes its clients from one factory per isolate (`useGitHttpClient`); ours finds the
// exchange it serves in the current Zone, so two exchanges at once keep their own settings.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:git_dart/git_dart.dart';

import '../git_errors.dart';
import '../git_types.dart';
import 'flat_tree.dart';
import 'pack_counter.dart';

typedef GitHttpClientFactory = GitHttpClient Function();

/// One network operation: the client to use and who wants to hear how far it is.
final class HttpExchange {
  HttpExchange({GitHttpClientFactory? client, this.progress, this.timeout = gitHttpTimeout})
      : client = client ?? IoGitHttpClient.new;
  final GitHttpClientFactory client;
  final GitProgressCallback? progress;

  /// How long nothing may happen: no bytes sent, none received.
  final Duration timeout;

  final _sinceReport = Stopwatch();

  /// Reports [step], at most ten times a second unless it [matters] (a first or last one).
  void report(GitProgress Function() step, {bool matters = false}) {
    if (progress == null) return;
    if (!matters && _sinceReport.isRunning && _sinceReport.elapsedMilliseconds < 100) return;
    _sinceReport
      ..reset()
      ..start();
    progress!(step());
  }

  static const _key = #noteDuoGitExchange;

  /// Runs [body] (git_dart calls) with this exchange's client.
  Future<T> run<T>(Future<T> Function() body) {
    useGitHttpClient(() => ExchangeClient(Zone.current[_key] as HttpExchange? ?? HttpExchange()));
    return runZoned(body, zoneValues: {_key: this});
  }
}

/// No answer for this long (headers, or the next bytes of a body): the exchange fails.
const gitHttpTimeout = Duration(seconds: 60);

final class ExchangeClient implements GitHttpClient {
  ExchangeClient(this.exchange) : _inner = exchange.client();
  final HttpExchange exchange;
  final GitHttpClient _inner;

  @override
  Future<GitHttpResponse> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    final GitHttpResponse response;
    try {
      response = await _send(method: method, url: url, headers: headers, body: body);
    } on Object catch (e) {
      throw networkError(e);
    }
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      _discard(response);
      throw statusError(status, response.header);
    }
    if (method == 'GET' && url.path.endsWith('/info/refs')) {
      final service = url.queryParameters['service'];
      if (!(response.header('content-type') ?? '').contains('application/x-$service-advertisement')) {
        _discard(response);
        throw const GitUnsupportedServer();
      }
    }
    return _Response(response, exchange, isFetch: method == 'POST' && url.path.endsWith('/git-upload-pack'));
  }

  /// The answer's headers, or an error once nothing came for the exchange's timeout.
  Future<GitHttpResponse> _send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    List<int>? body,
  }) =>
      _inner.send(method: method, url: url, headers: headers, body: body).timeout(exchange.timeout);

  /// POSTs [body]. It goes on for as long as its bytes do: only [HttpExchange.timeout] without
  /// one ends it. Once all is sent the server works through it before it answers: it has five
  /// times that. [onSent]: the bytes the connection took so far.
  Future<GitHttpResponse> upload({
    required Uri url,
    required Map<String, String> headers,
    required UploadBody body,
    void Function(int bytes)? onSent,
  }) async {
    final answer = Completer<GitHttpResponse>();
    Timer? watch;
    void alive(Duration limit) {
      watch?.cancel();
      if (!answer.isCompleted) {
        watch = Timer(limit, () => answer.completeError(TimeoutException('no answer', limit)));
      }
    }

    alive(exchange.timeout);
    final inner = _inner;
    final sending = inner is IoGitHttpClient
        ? inner.upload(url, headers, body, (bytes) {
            alive(bytes < body.length ? exchange.timeout : exchange.timeout * 5);
            if (!answer.isCompleted) onSent?.call(bytes);
          })
        : collect(body.pieces()).then((all) => inner.send(method: 'POST', url: url, headers: headers, body: all));
    unawaited(sending.then((r) => answer.isCompleted ? null : answer.complete(r), onError: (Object e, StackTrace st) {
      if (!answer.isCompleted) answer.completeError(e, st);
    }));
    final GitHttpResponse response;
    try {
      response = await answer.future;
    } on Object catch (e) {
      throw networkError(e);
    } finally {
      watch?.cancel();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _discard(response);
      throw statusError(response.statusCode, response.header);
    }
    return _Response(response, exchange, isFetch: false, patience: exchange.timeout * 5);
  }

  void _discard(GitHttpResponse response) => unawaited(response.body.drain<void>().catchError((Object _) {}));

  @override
  void close() => _inner.close();
}

final class _Response implements GitHttpResponse {
  _Response(this._inner, this._exchange, {required this.isFetch, Duration? patience})
      : patience = patience ?? _exchange.timeout;
  final GitHttpResponse _inner;
  final HttpExchange _exchange;

  /// Its pack's bytes and objects are counted.
  final bool isFetch;

  /// How long its next bytes may take.
  final Duration patience;

  @override
  int get statusCode => _inner.statusCode;
  @override
  String? header(String name) => _inner.header(name);

  @override
  Stream<List<int>> get body {
    final pack = isFetch && _exchange.progress != null ? PackCounter() : null;
    var received = 0;
    return _inner.body
        .timeout(patience, onTimeout: (sink) => sink.addError(const GitNetworkError('timed out')))
        .transform(StreamTransformer.fromHandlers(
          handleData: (data, sink) {
            if (pack != null) {
              final started = pack.started;
              pack.add(data);
              received += data.length;
              if (pack.started) {
                _exchange.report(
                    () => GitProgress(GitPhase.downloading, completed: received, fraction: pack.fraction),
                    matters: !started);
              }
            }
            sink.add(data);
          },
          handleError: (error, stack, sink) => sink.addError(networkError(error), stack),
          handleDone: (sink) {
            if (pack?.started ?? false) {
              _exchange.report(() => const GitProgress(GitPhase.indexing), matters: true);
            }
            sink.close();
          },
        ));
  }
}

/// dart:io's client (git_dart's own default isn't exported).
final class IoGitHttpClient implements GitHttpClient {
  final HttpClient _client = HttpClient()..connectionTimeout = const Duration(seconds: 30);

  @override
  Future<GitHttpResponse> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    final request = await _client.openUrl(method, url);
    headers.forEach(request.headers.set);
    if (body != null) request.add(body);
    return _IoResponse(await request.close());
  }

  /// In pieces, each waiting for the connection to take it: how far the upload is.
  Future<GitHttpResponse> upload(
      Uri url, Map<String, String> headers, UploadBody body, void Function(int bytes) onSent) async {
    final request = await _client.openUrl('POST', url);
    headers.forEach(request.headers.set);
    request.contentLength = body.length;
    var sent = 0;
    await for (final piece in body.pieces()) {
      request.add(piece);
      await request.flush();
      onSent(sent += piece.length);
    }
    return _IoResponse(await request.close());
  }

  @override
  void close() => _client.close(force: true);
}

/// What an upload sends: [head], then [file].
final class UploadBody {
  UploadBody(this.head, [this.file]) : length = head.length + (file?.lengthSync() ?? 0);
  final Uint8List head;
  final File? file;
  final int length;

  Stream<Uint8List> pieces() async* {
    yield head;
    final reader = await file?.open();
    if (reader == null) return;
    try {
      for (var left = length - head.length; left > 0;) {
        final piece = await reader.read(64 * 1024);
        if (piece.isEmpty) throw const FileSystemException('The upload changed while it was sent');
        yield piece;
        left -= piece.length;
      }
    } finally {
      await reader.close();
    }
  }
}

final class _IoResponse implements GitHttpResponse {
  _IoResponse(this._response);
  final HttpClientResponse _response;
  @override
  int get statusCode => _response.statusCode;
  @override
  String? header(String name) => _response.headers.value(name);
  @override
  Stream<List<int>> get body => _response;
}

GitException statusError(int status, String? Function(String name) header, {DateTime? now}) {
  final retry = retryAfter(header, now ?? DateTime.now());
  return switch (status) {
    401 => const GitAuthFailed(),
    // GitHub answers rate limiting with 403 + Retry-After or x-ratelimit headers.
    403 => retry != null ? GitRateLimited(retry) : const GitForbidden(),
    404 => const GitRepositoryNotFound(),
    429 => GitRateLimited(retry),
    >= 500 && < 600 when retry != null => GitRateLimited(retry),
    _ => GitServerError(status),
  };
}

Duration? retryAfter(String? Function(String name) header, DateTime now) {
  Duration until(DateTime date) {
    final wait = date.difference(now);
    return wait.isNegative ? Duration.zero : wait;
  }

  final value = header('retry-after')?.trim();
  if (value != null && value.isNotEmpty) {
    final seconds = double.tryParse(value);
    if (seconds != null) return Duration(milliseconds: (seconds * 1000).round());
    try {
      return until(HttpDate.parse(value));
    } on Exception {
      // Neither seconds nor a date: look at the rate limit headers.
    }
  }
  if (header('x-ratelimit-remaining') == '0') {
    final reset = int.tryParse(header('x-ratelimit-reset') ?? '');
    if (reset != null) return until(DateTime.fromMillisecondsSinceEpoch(reset * 1000, isUtc: true));
  }
  return null;
}

/// The errno values that mean the network itself is gone (ENETDOWN, ENETUNREACH, EHOSTUNREACH).
/// Not a connection that was cut (ECONNRESET, ENOTCONN, EPIPE): the server or something on the
/// way did that, and calling it "offline" hid every failed upload (internal 1366).
final Set<int> _offlineErrors = Platform.isWindows
    ? const {10050, 10051, 10065}
    : Platform.isLinux || Platform.isAndroid
        ? const {100, 101, 113}
        : const {50, 51, 65};

GitException networkError(Object error) => switch (error) {
      GitException() => error,
      SocketException(:final osError?) when _offlineErrors.contains(osError.errorCode) => const GitOffline(),
      SocketException(:final message, :final osError) =>
        GitNetworkError([message, ?osError?.message].where((s) => s.isNotEmpty).join(': ')),
      TlsException(:final message) => GitNetworkError(message),
      HttpException(:final message) => GitNetworkError(message),
      TimeoutException() => const GitNetworkError('timed out'),
      _ => GitNetworkError(error.toString()),
    };

/// Runs a git_dart network operation, turning what it throws into GitExceptions.
Future<T> guardNetwork<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on GitException {
    rethrow;
  } on AuthenticationRequired {
    throw const GitAuthFailed();
  } on GitHttpException catch (e) {
    final status = RegExp(r'answered (\d+)').firstMatch(e.message)?[1];
    throw status == null ? GitProtocolError(e.message) : GitServerError(int.parse(status));
  } on MissingObjectException catch (e) {
    throw GitMissingObject(gid(e.id));
  } on FormatException catch (e) {
    throw GitProtocolError(e.message);
  } on StateError catch (e) {
    // git_dart's word for what the server said that it couldn't use.
    throw GitProtocolError(e.message);
  } on FileSystemException {
    rethrow; // local, not the network
  } on IOException catch (e) {
    throw networkError(e);
  } on TimeoutException catch (e) {
    throw networkError(e);
  }
}

/// A whole response body.
Future<Uint8List> collect(Stream<List<int>> body) async {
  final out = BytesBuilder(copy: false);
  await body.forEach(out.add);
  return out.takeBytes();
}
