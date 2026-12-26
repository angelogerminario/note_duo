/// How a note shows (internal PARITY M20): live preview (markers show on the caret's block only), source
/// (every block as written, markers dimmed), reading (drawn as away from the caret everywhere, not
/// editable).
enum NoteMode {
  livePreview('Live'),
  source('Source'),
  reading('Read');

  const NoteMode(this.label);

  final String label;

  static NoteMode named(String? name) => values.firstWhere((m) => m.name == name, orElse: () => livePreview);
}
