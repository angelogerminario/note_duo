/// JSON Canvas codec (unknown keys kept), geometry, editing, the noteduo.ink model and 3-way merge.
///
/// Pure Dart: never imports `package:flutter` or `dart:ui` (internal PLAN §5.3).
library;

export 'src/canvas_geometry.dart';
export 'src/editing.dart';
export 'src/geometry.dart';
export 'src/history.dart';
export 'src/ink.dart';
export 'src/ink_erase.dart';
export 'src/ink_geometry.dart';
export 'src/ink_nibs.dart';
export 'src/ink_shapes.dart';
export 'src/json.dart' show compactJson, jsonEquals, parseJson;
export 'src/lasso.dart';
export 'src/merge.dart';
export 'src/model.dart';
export 'src/paper.dart';
export 'src/paper_clip.dart';
export 'src/stroke_editing.dart';
