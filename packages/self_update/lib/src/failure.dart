/// Why an update was refused or didn't work, for the error log.
final class UpdateFailure implements Exception {
  const UpdateFailure(this.message, {this.offline = false});

  final String message;

  /// It was the connection: nothing to look into.
  final bool offline;

  @override
  String toString() => message;
}
