import '../metadata/note_metadata.dart' show LocalDate;

enum SlashKind {
  heading,
  bulletList,
  numberedList,
  taskList,
  quote,
  callout,
  divider,
  codeBlock,
  mathBlock,
  mermaid,
  table,

  /// Inserts nothing; asks the host to create a drawing (`PendingKind.createDrawing`).
  drawing,

  /// Inserts nothing; asks the host to pick an image.
  image,

  /// Inserts nothing; asks the host to take a photo with the camera.
  camera,

  /// Inserts nothing; asks the host for a new canvas (embedded, then opened).
  newCanvas,

  /// Inserts nothing; asks the host to pick a canvas of the vault.
  embedCanvas,

  /// `[[|]]`: opens link autocomplete.
  noteLink,

  /// `![[|]]`.
  embed,
  date,
}

/// A slash-menu template.
final class SlashTemplate {
  const SlashTemplate._(this.kind, {this.level = 0, this.name, this.date});
  const SlashTemplate.heading(int level) : this._(SlashKind.heading, level: level);
  const SlashTemplate.callout(String type) : this._(SlashKind.callout, name: type);

  /// [language] null: a fence without an info string.
  const SlashTemplate.codeBlock([String? language]) : this._(SlashKind.codeBlock, name: language);
  const SlashTemplate.date(LocalDate date) : this._(SlashKind.date, date: date);

  static const bulletList = SlashTemplate._(SlashKind.bulletList);
  static const numberedList = SlashTemplate._(SlashKind.numberedList);
  static const taskList = SlashTemplate._(SlashKind.taskList);
  static const quote = SlashTemplate._(SlashKind.quote);
  static const divider = SlashTemplate._(SlashKind.divider);
  static const mathBlock = SlashTemplate._(SlashKind.mathBlock);
  static const mermaid = SlashTemplate._(SlashKind.mermaid);
  static const table = SlashTemplate._(SlashKind.table);
  static const drawing = SlashTemplate._(SlashKind.drawing);
  static const image = SlashTemplate._(SlashKind.image);
  static const camera = SlashTemplate._(SlashKind.camera);
  static const newCanvas = SlashTemplate._(SlashKind.newCanvas);
  static const embedCanvas = SlashTemplate._(SlashKind.embedCanvas);
  static const noteLink = SlashTemplate._(SlashKind.noteLink);
  static const embed = SlashTemplate._(SlashKind.embed);

  final SlashKind kind;
  final int level;

  /// Callout type or code language.
  final String? name;
  final LocalDate? date;

  @override
  bool operator ==(Object other) =>
      other is SlashTemplate &&
      other.kind == kind &&
      other.level == level &&
      other.name == name &&
      other.date == date;

  @override
  int get hashCode => Object.hash(kind, level, name, date);
}

enum SlashGroup { text, lists, blocks, callouts, media, insert }

final class SlashItem {
  const SlashItem(this.id, this.title, this.keywords, this.group, this.template);

  /// Stable id (the UI maps it to an icon).
  final String id;
  final String title;
  final List<String> keywords;
  final SlashGroup group;
  final SlashTemplate template;
}

const calloutTypes = [
  'note',
  'tip',
  'info',
  'important',
  'warning',
  'danger',
  'question',
  'success',
  'failure',
  'bug',
  'example',
  'quote',
  'abstract',
  'todo',
];

/// Everything the slash menu offers, in display order. A title is the name the thing has everywhere
/// (the app's `EditorName`); its older names are keywords.
List<SlashItem> slashItems(LocalDate today) => [
  const SlashItem('h1', 'Heading 1', ['h1', 'title', 'heading'], SlashGroup.text, SlashTemplate.heading(1)),
  const SlashItem(
    'h2',
    'Heading 2',
    ['h2', 'heading', 'subtitle'],
    SlashGroup.text,
    SlashTemplate.heading(2),
  ),
  const SlashItem('h3', 'Heading 3', ['h3', 'heading'], SlashGroup.text, SlashTemplate.heading(3)),
  for (final level in const [4, 5, 6])
    SlashItem(
      'h$level',
      'Heading $level',
      ['h$level', 'heading'],
      SlashGroup.text,
      SlashTemplate.heading(level),
    ),
  const SlashItem('quote', 'Quote', ['blockquote', '>'], SlashGroup.text, SlashTemplate.quote),
  const SlashItem(
    'bullet',
    'Bullets',
    ['bulleted list', 'ul', 'unordered', '-', 'bullet'],
    SlashGroup.lists,
    SlashTemplate.bulletList,
  ),
  const SlashItem(
    'numbered',
    'Numbers',
    ['numbered list', 'ol', 'ordered', '1.'],
    SlashGroup.lists,
    SlashTemplate.numberedList,
  ),
  const SlashItem(
    'task',
    'Task',
    ['todo', 'checkbox', 'check', '[]'],
    SlashGroup.lists,
    SlashTemplate.taskList,
  ),
  const SlashItem(
    'divider',
    'Divider',
    ['hr', 'rule', 'line', '---', 'separator'],
    SlashGroup.blocks,
    SlashTemplate.divider,
  ),
  const SlashItem(
    'code',
    'Code Block',
    ['code', '```', 'snippet', 'pre'],
    SlashGroup.blocks,
    SlashTemplate.codeBlock(),
  ),
  const SlashItem(
    'math',
    'Formula',
    ['math block', 'latex', 'equation', r'$$', 'tex'],
    SlashGroup.blocks,
    SlashTemplate.mathBlock,
  ),
  const SlashItem(
    'mermaid',
    'Diagram',
    ['mermaid diagram', 'chart', 'flowchart', 'graph'],
    SlashGroup.blocks,
    SlashTemplate.mermaid,
  ),
  const SlashItem('table', 'Table', ['grid', 'columns', 'rows'], SlashGroup.blocks, SlashTemplate.table),
  const SlashItem('image', 'Picture', ['image', 'photo', 'img'], SlashGroup.media, SlashTemplate.image),
  // A picture straight from the camera; the host offers it only where there is a camera.
  const SlashItem(
    'camera',
    'Camera',
    ['take photo', 'photo', 'snap'],
    SlashGroup.media,
    SlashTemplate.camera,
  ),
  const SlashItem(
    'canvas-new',
    'New Canvas',
    ['canvas', 'board', 'whiteboard', 'draw'],
    SlashGroup.media,
    SlashTemplate.newCanvas,
  ),
  const SlashItem(
    'canvas-embed',
    'Pick Canvas',
    ['embed canvas', 'canvas', 'board', 'existing'],
    SlashGroup.media,
    SlashTemplate.embedCanvas,
  ),
  const SlashItem(
    'link',
    'Note Link',
    ['link to note', 'wikilink', '[[', 'reference'],
    SlashGroup.insert,
    SlashTemplate.noteLink,
  ),
  const SlashItem('embed', 'Embed Note', ['transclude', '![[', 'include'], SlashGroup.insert, SlashTemplate.embed),
  SlashItem(
    'date',
    'Today',
    const ["today's date", 'date', 'now'],
    SlashGroup.insert,
    SlashTemplate.date(today),
  ),
  // Written as today's is.
  SlashItem(
    'yesterday',
    'Yesterday',
    const ["yesterday's date", 'date'],
    SlashGroup.insert,
    SlashTemplate.date(today.addDays(-1)),
  ),
  SlashItem(
    'tomorrow',
    'Tomorrow',
    const ["tomorrow's date", 'date'],
    SlashGroup.insert,
    SlashTemplate.date(today.addDays(1)),
  ),
  for (final type in calloutTypes)
    SlashItem(
      'callout-$type',
      'Callout: ${type[0].toUpperCase()}${type.substring(1)}',
      ['callout', 'admonition', type],
      SlashGroup.callouts,
      SlashTemplate.callout(type),
    ),
];

/// Ranked filter: title prefix > exact keyword > title word prefix > keyword prefix >
/// subsequence of the title. Ties keep the catalog order.
List<SlashItem> filterSlashItems(List<SlashItem> items, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return items;
  int? score(SlashItem item) {
    final title = item.title.toLowerCase();
    if (title.startsWith(q)) return 0;
    if (item.keywords.any((k) => k.toLowerCase() == q)) return 1;
    if (title.split(RegExp('[ :]')).any((w) => w.startsWith(q))) return 2;
    if (item.keywords.any((k) => k.toLowerCase().startsWith(q))) return 3;
    if (_isSubsequence(q, title)) return 4;
    return null;
  }

  final scored = [
    for (var i = 0; i < items.length; i++)
      if (score(items[i]) case final s?) (s, i, items[i]),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final s in scored) s.$3];
}

bool _isSubsequence(String needle, String hay) {
  var j = 0;
  for (var i = 0; i < hay.length && j < needle.length; i++) {
    if (hay[i] == needle[j]) j++;
  }
  return j == needle.length;
}
