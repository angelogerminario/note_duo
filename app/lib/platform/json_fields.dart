/// Typed reads from decoded JSON or a platform channel's map: null when the value is missing
/// or of another type, so one odd field never throws.
extension JsonFields on Map<Object?, Object?> {
  String? string(Object key) => switch (this[key]) {
    final String s => s,
    _ => null,
  };

  int? integer(Object key) => switch (this[key]) {
    final int i => i,
    _ => null,
  };

  bool? flag(Object key) => switch (this[key]) {
    final bool b => b,
    _ => null,
  };

  /// A date written as ISO 8601 text.
  DateTime? date(Object key) => switch (this[key]) {
    final String s => DateTime.tryParse(s),
    _ => null,
  };
}
