/// Why a CalDAV request failed, in words the app shows; [status] the server's, if it answered.
class DavFailure implements Exception {
  const DavFailure(this.message, {this.status});

  final String message;
  final int? status;

  /// The server's answer [status] to a request, in words.
  factory DavFailure.status(int status) => switch (status) {
    401 => const DavFailure('The user name or password is wrong.', status: 401),
    403 => const DavFailure('The server doesn’t allow this.', status: 403),
    404 => const DavFailure('Not found on the server (404).', status: 404),
    412 => const DavChanged(),
    507 => const DavFailure('The account is full.', status: 507),
    _ => DavFailure('The server said $status.', status: status),
  };

  @override
  String toString() => message;
}

/// A write refused because the event changed on the server since it was read (412: its ETag
/// no longer matches), or a new one whose name is taken.
class DavChanged extends DavFailure {
  const DavChanged() : super('It changed on the server since it was read.', status: 412);
}
