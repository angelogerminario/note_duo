/// How a notification comes (an event's own choice, a calendar's on this device, a to-do's by
/// its flag). YAML 1.1 reads a plain `off` as false: [named] takes both.
enum Urgency {
  /// None at all, not in the morning's summary either.
  off('Off', 'No notification'),

  /// Without a sound; all day, only in the morning's summary.
  quiet('Quiet', 'No sound'),

  /// With a sound.
  normal('Normal', 'A sound'),

  /// With a sound, through a Focus too (where the system lets it).
  urgent('Urgent', 'A sound, even in a Focus');

  const Urgency(this.label, this.detail);

  final String label, detail;

  /// The one named [name] (an event's `urgency:`); null for none or another word.
  static Urgency? named(String? name) => switch (name?.trim().toLowerCase()) {
    'false' => off,
    final word => values.where((u) => u.name == word).firstOrNull,
  };

  bool operator >(Urgency other) => index > other.index;
}
