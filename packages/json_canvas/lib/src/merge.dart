import 'codec.dart';
import 'geometry.dart';
import 'ink.dart';
import 'json.dart';
import 'model.dart';

// Three-way merge of two versions of a canvas (sync): by node/arrow id, key by key, on the raw
// JSON so keys we don't know merge too. Ink merges stroke by stroke.

/// Merges card text changed on both sides; null = can't (ours is kept, counted as a conflict).
typedef CanvasTextMerger = String? Function(String base, String ours, String theirs);

final class CanvasMergeResult {
  const CanvasMergeResult(this.text, {required this.hasConflicts});

  /// The merged file.
  final String text;

  /// Both sides changed the same thing differently somewhere; ours was kept there.
  final bool hasConflicts;
}

abstract final class CanvasMerge {
  /// Null when [ours] or [theirs] isn't a canvas. A missing or broken [base] counts as empty.
  static CanvasMergeResult? merge({String? base, required String ours, required String theirs, CanvasTextMerger? text}) {
    final o = _root(ours), t = _root(theirs);
    if (o == null || t == null) return null;
    final b = (base == null ? null : _root(base)) ?? const <String, Object?>{};
    final merger = _Merger(text);
    final merged = merger.object(b, o, t, skipping: const {'nodes', 'edges'});
    final nodes = _list(_items(b, 'nodes'), _items(o, 'nodes'), _items(t, 'nodes'), merger.node);
    final nodeIds = {for (final n in nodes) ?jsonString(n, 'id')};
    final edges = _list(_items(b, 'edges'), _items(o, 'edges'), _items(t, 'edges'), (b, o, t) => merger.object(b ?? const {}, o, t))
        // An arrow whose card is gone would dangle.
        .where((e) => nodeIds.contains(jsonString(e, 'fromNode')) && nodeIds.contains(jsonString(e, 'toNode')));
    merged
      ..['nodes'] = nodes
      ..['edges'] = edges.toList();
    return CanvasMergeResult(decodeCanvasRoot(merged).encode(), hasConflicts: merger.hasConflicts);
  }

  static JsonObject? _root(String text) {
    if (isBlankJson(text)) return {};
    try {
      return jsonObject(parseJson(text));
    } on FormatException {
      return null;
    }
  }

  static List<JsonObject> _items(JsonObject root, String key) => switch (root[key]) {
        final List<Object?> list => list.whereType<JsonObject>().toList(),
        _ => const [],
      };

  /// Items by id: kept when both have it (merged), when one side added it, or when one side
  /// changed what the other deleted. Ours first, in its order; then what only theirs has.
  static List<JsonObject> _list(
    List<JsonObject> base,
    List<JsonObject> ours,
    List<JsonObject> theirs,
    JsonObject Function(JsonObject? base, JsonObject ours, JsonObject theirs) both,
  ) {
    Map<String, JsonObject> byId(List<JsonObject> list) {
      final out = <String, JsonObject>{};
      for (final item in list) {
        if (jsonString(item, 'id') case final id?) out.putIfAbsent(id, () => item);
      }
      return out;
    }

    final baseById = byId(base), oursById = byId(ours), theirsById = byId(theirs);
    final out = <JsonObject>[];
    for (final item in ours) {
      final id = jsonString(item, 'id');
      final other = id == null ? null : theirsById[id];
      final original = id == null ? null : baseById[id];
      if (id == null) {
        out.add(item);
      } else if (other != null) {
        out.add(both(original, item, other));
      } else if (original == null || !jsonEquals(item, original)) {
        out.add(item);
      }
    }
    for (final item in theirs) {
      final id = jsonString(item, 'id');
      if (id == null || oursById.containsKey(id)) continue;
      final original = baseById[id];
      if (original == null || !jsonEquals(item, original)) out.add(item);
    }
    return out;
  }
}

final class _Merger {
  _Merger(this.text);

  final CanvasTextMerger? text;
  bool hasConflicts = false;

  static const _placement = ['x', 'y', 'width', 'height', 'noteduo'];

  /// Key by key; [skipping] keys keep their place with a placeholder value.
  JsonObject object(JsonObject base, JsonObject ours, JsonObject theirs,
      {Set<String> skipping = const {}, bool isTextNode = false}) {
    final out = <String, Object?>{};
    for (final key in [...ours.keys, ...theirs.keys.where((k) => !ours.containsKey(k))]) {
      if (skipping.contains(key)) {
        out[key] = null;
        continue;
      }
      final o = jsonValue(ours, key), t = jsonValue(theirs, key), b = jsonValue(base, key);
      Object? value;
      if (jsonEquals(o, t) || jsonEquals(t, b)) {
        value = o;
      } else if (jsonEquals(o, b)) {
        value = t;
      } else if (o is JsonObject && t is JsonObject) {
        value = object(jsonObject(b) ?? const {}, o, t);
      } else if (isTextNode && key == 'text' && o is String && t is String) {
        value = text?.call(b is String ? b : '', o, t);
        if (value == null) {
          hasConflicts = true;
          value = o;
        }
      } else {
        hasConflicts = true;
        value = o;
      }
      if (!identical(value, absentJson)) out[key] = value;
    }
    return out;
  }

  JsonObject node(JsonObject? base, JsonObject ours, JsonObject theirs) {
    final b = base ?? const <String, Object?>{};
    final oi = _ink(ours), ti = _ink(theirs), bi = _ink(b);
    if (identical(oi, absentJson) ||
        identical(ti, absentJson) ||
        jsonEquals(oi, ti) ||
        jsonEquals(oi, bi) ||
        jsonEquals(ti, bi)) {
      return object(b, ours, theirs, isTextNode: jsonString(ours, 'type') == 'text');
    }
    // Both sides drew (or erased) in the same drawing.
    final conflictsBefore = hasConflicts;
    final out = object(b, ours, theirs);
    hasConflicts = conflictsBefore;
    final o = nodeFromJson(ours), t = nodeFromJson(theirs);
    final merged = o.ink != null && t.ink != null ? _mergedInk(nodeFromJson(b).ink, o, t) : null;
    if (merged == null) {
      // One side moved or resized it meanwhile: ours stays.
      hasConflicts = true;
      for (final key in _placement) {
        _copy(out, ours, key);
      }
      return out;
    }
    final json = nodeToJson(o.copyWith(frame: merged.frame, content: InkContent(merged.ink)));
    for (final key in _placement) {
      _copy(out, json, key);
    }
    return out;
  }

  static Object? _ink(JsonObject node) {
    final extra = jsonObject(node['noteduo']);
    return extra == null ? absentJson : jsonValue(extra, 'ink');
  }

  static void _copy(JsonObject out, JsonObject from, String key) {
    if (from.containsKey(key)) {
      out[key] = from[key];
    } else {
      out.remove(key);
    }
  }

  static ({CanvasRect frame, InkDrawing ink})? _mergedInk(InkDrawing? base, CanvasNode ours, CanvasNode theirs) {
    final oi = ours.ink!, ti = theirs.ink!;
    final shiftX = ours.frame.left - oi.reference.left, shiftY = ours.frame.top - oi.reference.top;
    final theirShiftX = theirs.frame.left - ti.reference.left, theirShiftY = theirs.frame.top - ti.reference.top;
    if (!oi.placement(ours.frame).isIdentityScale ||
        !ti.placement(theirs.frame).isIdentityScale ||
        (shiftX - theirShiftX).abs() >= 0.01 ||
        (shiftY - theirShiftY).abs() >= 0.01) {
      return null;
    }
    String key(InkStroke s) => compactJson(strokeToJson(s));
    final baseKeys = {for (final s in base?.strokes ?? const <InkStroke>[]) key(s)};
    final oursKeys = [for (final s in oi.strokes) key(s)], theirsKeys = [for (final s in ti.strokes) key(s)];
    final oursSet = oursKeys.toSet(), theirsSet = theirsKeys.toSet();
    final strokes = [
      for (var i = 0; i < oi.strokes.length; i++)
        if (!baseKeys.contains(oursKeys[i]) || theirsSet.contains(oursKeys[i])) oi.strokes[i],
      for (var i = 0; i < ti.strokes.length; i++)
        if (!baseKeys.contains(theirsKeys[i]) && !oursSet.contains(theirsKeys[i])) ti.strokes[i],
    ];
    // The text read stays (stale until a recognizer reads the merged strokes again).
    final ink = InkDrawing(
      reference: oi.reference,
      strokes: strokes,
      text: oi.text ?? ti.text,
      textOf: oi.text != null ? oi.textOf : ti.textOf,
    );
    final bounds = ink.strokeBounds;
    if (bounds == null) return (frame: ours.frame, ink: ink);
    final frame = bounds.translate(shiftX, shiftY).integral;
    return (frame: frame, ink: ink.copyWith(reference: frame.translate(-shiftX, -shiftY)));
  }
}
