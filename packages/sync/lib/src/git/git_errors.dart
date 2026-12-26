// Every failure a git backend reports. The sync UI turns these into plain words;
// [GitException.isTransient] drives the loop's backoff.
import 'git_types.dart';

sealed class GitException implements Exception {
  const GitException();

  /// Worth retrying later without the user doing anything.
  bool get isTransient => false;

  @override
  bool operator ==(Object other) =>
      other is GitException && other.runtimeType == runtimeType && other.toString() == toString();
  @override
  int get hashCode => toString().hashCode;
}

// Remote / network.

/// 401: no token, a wrong token or an expired one.
final class GitAuthFailed extends GitException {
  const GitAuthFailed();
  @override
  String toString() => 'GitAuthFailed';
}

/// 403: the token can't do this (e.g. a read-only token pushing).
final class GitForbidden extends GitException {
  const GitForbidden();
  @override
  String toString() => 'GitForbidden';
}

/// 404: the repository doesn't exist or the token can't see it.
final class GitRepositoryNotFound extends GitException {
  const GitRepositoryNotFound();
  @override
  String toString() => 'GitRepositoryNotFound';
}

/// 429, or a 403/5xx with Retry-After or an exhausted rate limit: wait [retryAfter] when
/// the server said.
final class GitRateLimited extends GitException {
  const GitRateLimited([this.retryAfter]);
  final Duration? retryAfter;
  @override
  bool get isTransient => true;
  @override
  String toString() => 'GitRateLimited(${retryAfter?.inSeconds})';
}

final class GitServerError extends GitException {
  const GitServerError(this.status);
  final int status;
  @override
  bool get isTransient => true;
  @override
  String toString() => 'GitServerError($status)';
}

/// No network, or it went away during the exchange.
final class GitOffline extends GitException {
  const GitOffline();
  @override
  bool get isTransient => true;
  @override
  String toString() => 'GitOffline';
}

/// Any other connection failure (refused, TLS, timed out, closed early).
final class GitNetworkError extends GitException {
  const GitNetworkError(this.message);
  final String message;
  @override
  bool get isTransient => true;
  @override
  String toString() => 'GitNetworkError($message)';
}

/// The server doesn't speak git's smart HTTP protocol (a web page, a dumb server).
final class GitUnsupportedServer extends GitException {
  const GitUnsupportedServer();
  @override
  String toString() => 'GitUnsupportedServer';
}

/// The remote has branches, but not this one.
final class GitBranchNotFound extends GitException {
  const GitBranchNotFound(this.branch);
  final String branch;
  @override
  String toString() => 'GitBranchNotFound($branch)';
}

/// The remote branch moved since we last looked (someone pushed): fetch, merge, push again.
final class GitPushRejectedStale extends GitException {
  const GitPushRejectedStale();
  @override
  bool get isTransient => true;
  @override
  String toString() => 'GitPushRejectedStale';
}

/// The server refused the push for another reason (a protected branch, a hook).
final class GitPushRejected extends GitException {
  const GitPushRejected(this.reason);
  final String reason;
  @override
  String toString() => 'GitPushRejected($reason)';
}

/// The connection went ([cause]) while something was being uploaded. [kept]: bytes of files that
/// arrived and stay there, so the next try goes on from them.
final class GitUploadInterrupted extends GitException {
  const GitUploadInterrupted(this.cause, {this.kept = 0});
  final GitException cause;
  final int kept;
  @override
  bool get isTransient => true;
  @override
  String toString() => 'GitUploadInterrupted($cause, kept $kept)';
}

/// The host takes no file this big ([limit] bytes).
final class GitFileTooBig extends GitException {
  const GitFileTooBig(this.path, this.size, this.limit);
  final String path;
  final int size, limit;
  @override
  String toString() => 'GitFileTooBig($path, $size of $limit)';
}

/// The server said something the protocol doesn't allow.
final class GitProtocolError extends GitException {
  const GitProtocolError(this.message);
  final String message;
  @override
  String toString() => 'GitProtocolError($message)';
}

// Local.

final class GitNotARepository extends GitException {
  const GitNotARepository(this.folder);
  final String folder;
  @override
  String toString() => 'GitNotARepository($folder)';
}

final class GitMissingObject extends GitException {
  const GitMissingObject(this.id);
  final GitId id;
  @override
  String toString() => 'GitMissingObject(${id.hex})';
}

/// .gitattributes asks for a filter that isn't installed (an encrypted vault whose key isn't
/// on this device): nothing is committed or checked out.
final class GitFilterUnavailable extends GitException {
  const GitFilterUnavailable(this.name);
  final String name;
  @override
  String toString() => 'GitFilterUnavailable($name)';
}

/// [path] would be stored readable, though the encryption rules this device agreed to encrypt it: the rules in
/// the vault changed. Nothing is stored until the user decides.
final class GitEncryptionLost extends GitException {
  const GitEncryptionLost(this.path);
  final String path;
  @override
  String toString() => 'GitEncryptionLost($path)';
}

/// The filter refused a file (a wrong key, or a file changed by someone without the key).
final class GitFilterFailed extends GitException {
  const GitFilterFailed(this.path, this.message);
  final String path;
  final String message;
  @override
  String toString() => 'GitFilterFailed($path: $message)';
}
