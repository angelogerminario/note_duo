import 'package:obsidian_md/obsidian_md.dart';

import 'editor_doc.dart';

// The open note's link reference definitions (CommonMark §4.7), for `[text][label]`, and its
// footnotes with their numbers: found once per version of its blocks, as the table charts are.

final _notes = Expando<Footnotes>('footnotes');
final _found = Expando<LinkRefs>('link refs');

extension DocLinkRefs on EditorDoc {
  /// The note's definitions: which blocks are ones, and each label's.
  LinkRefs get linkRefs => _found[blocks] ??= LinkRefs.of([for (final b in blocks) b.block]);

  /// The note's footnotes.
  Footnotes get footnotes => _notes[blocks] ??= Footnotes.of([for (final b in blocks) b.block], linkRefs);
}
