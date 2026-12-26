import 'pdf_annots.dart';
import 'pdf_file.dart';

// What a save writes, and the strokes not saved yet moved onto a PDF that changed elsewhere
// (docs/formats/PDF.md "Saving"): by stroke, by its id.

/// What changed on a page from [saved] (as the file has it) to [now] (as the view has it); null
/// when nothing did. A changed stroke is removed and added again (the same id).
PdfPageChange? inkChange(List<PdfInk> saved, List<PdfInk> now) {
  final before = {for (final ink in saved) ink.id: ink};
  final add = <PdfInk>[], remove = <String>{}, ids = <String>{};
  for (final ink in now) {
    ids.add(ink.id);
    final old = before[ink.id];
    if (old == null) {
      add.add(ink);
    } else if (!old.sameAs(ink)) {
      remove.add(ink.id);
      add.add(ink);
    }
  }
  for (final id in before.keys) {
    if (!ids.contains(id)) remove.add(id);
  }
  return add.isEmpty && remove.isEmpty ? null : (add: add, remove: remove);
}

/// The view's strokes [now] (it read [saved]) moved onto [fresh], what the file has after it
/// changed elsewhere: those added or changed since stay as they are now (new ones last), those
/// removed since stay removed, the rest are [fresh]'s (another app's changes kept).
List<PdfInk> rebaseInk(List<PdfInk> saved, List<PdfInk> now, List<PdfInk> fresh) {
  final change = inkChange(saved, now);
  if (change == null) return fresh;
  final mine = {for (final ink in change.add) ink.id: ink};
  final out = <PdfInk>[];
  for (final ink in fresh) {
    final changed = mine.remove(ink.id);
    if (changed != null) {
      out.add(changed);
    } else if (!change.remove.contains(ink.id)) {
      out.add(ink);
    }
  }
  return out..addAll(mine.values);
}
