import 'package:flutter/widgets.dart';

import '../model/editor_link.dart';
import 'block_line.dart';

// Which block is under a point, among the ones on screen (the editor's gestures).

/// The note offset under a global point in the nearest of [views] (the blocks on screen).
int? offsetAmong(Iterable<BlockLineState> views, Offset global) {
  BlockLineState? nearest;
  var distance = double.infinity;
  for (final view in views) {
    final box = view.box;
    if (box == null || !box.attached || !box.hasSize) continue;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    if (global.dy >= top && global.dy < bottom) return view.offsetAt(global);
    final d = global.dy < top ? top - global.dy : global.dy - bottom;
    if (d < distance) {
      distance = d;
      nearest = view;
    }
  }
  if (nearest == null) return null;
  final box = nearest.box!;
  final top = box.localToGlobal(Offset.zero).dy;
  return nearest.offsetAt(Offset(global.dx, global.dy.clamp(top + 1, top + box.size.height - 1)));
}

/// The block id of the task whose box [global] is near (within its finger-sized target; the
/// nearer box when two targets overlap), or null.
int? taskAmong(Iterable<BlockLineState> views, Offset global) {
  int? found;
  var distance = double.infinity;
  for (final view in views) {
    final target = view.taskTarget;
    if (target == null || !target.contains(global)) continue;
    final d = (global.dy - target.center.dy).abs();
    if (d < distance) {
      distance = d;
      found = view.block.id;
    }
  }
  return found;
}

/// The block id of the callout whose chevron is under [global], or null.
int? foldAmong(Iterable<BlockLineState> views, Offset global) {
  for (final view in views) {
    if (view.foldTarget?.contains(global) ?? false) return view.block.id;
  }
  return null;
}

/// The link under [global] in any block on screen, or null.
EditorLink? linkAmong(Iterable<BlockLineState> views, Offset global) {
  for (final view in views) {
    if (view.linkAt(global) case final link?) return link;
  }
  return null;
}
