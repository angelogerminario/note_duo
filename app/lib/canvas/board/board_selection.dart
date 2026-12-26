import 'package:flutter/foundation.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../ink/ink_tool.dart';
import '../../ink/ink_tools.dart';
import '../cards/card_overflow.dart';
import '../cards/card_strip.dart' show StripGeometry;
import 'board_pulls.dart';

/// What a label field names: an arrow (its label) or a group (`group`: its name).
typedef LabelTarget = ({String id, bool group});

/// What is selected on a board: cards, groups and drawings ([nodes]), arrows ([edges]) and
/// strokes of drawings, each stroke an element of its own ([strokes];
/// the file keeps them in drawings). Strokes making a whole drawing are its node.
@immutable
class CanvasSelection {
  const CanvasSelection({this.nodes = const {}, this.edges = const {}, this.strokes = const {}});

  static const none = CanvasSelection();

  final Set<String> nodes, edges;
  final Set<StrokeRef> strokes;

  bool get isEmpty => nodes.isEmpty && edges.isEmpty && strokes.isEmpty;

  /// How many things are selected (each stroke one).
  int get count => nodes.length + edges.length + strokes.length;

  /// Only what is still on [doc] (after an undo or a change from elsewhere).
  CanvasSelection on(CanvasDoc doc) {
    final n = {
      for (final id in nodes)
        if (doc.node(id) != null) id,
    };
    final e = {
      for (final id in edges)
        if (doc.edge(id) != null) id,
    };
    final s = {
      for (final ref in strokes)
        if (doc.placedStroke(ref) != null) ref,
    };
    return n.length == nodes.length && e.length == edges.length && s.length == strokes.length
        ? this
        : CanvasSelection(nodes: n, edges: e, strokes: s);
  }

  /// The strokes making a whole drawing as its node; strokes of a drawing selected whole go.
  CanvasSelection whole(CanvasDoc doc) {
    final pick = doc.wholeDrawings(strokes.where((r) => !nodes.contains(r.node)));
    return CanvasSelection(nodes: {...nodes, ...pick.nodes}, edges: edges, strokes: pick.strokes);
  }

  /// The selection's own box as drawn at [scale], when it is one card, group, drawing or stroke
  /// (its handles).
  CanvasRect? singleBox(CanvasDoc doc, double scale) {
    if (count != 1) return null;
    if (strokes.isNotEmpty) return doc.strokeBoundsOf(strokes);
    final node = nodes.isEmpty ? null : doc.node(nodes.single);
    return node == null ? null : StripGeometry.drawn(node, scale);
  }

  /// The box around the selected cards, groups, drawings and strokes.
  CanvasRect? boundsOn(CanvasDoc doc) => unionOf([?doc.boundsOf(nodes), ?doc.strokeBoundsOf(strokes)]);

  @override
  bool operator ==(Object other) =>
      other is CanvasSelection &&
      setEquals(other.nodes, nodes) &&
      setEquals(other.edges, edges) &&
      setEquals(other.strokes, strokes);
  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(nodes),
    Object.hashAllUnordered(edges),
    Object.hashAllUnordered(strokes),
  );
}

/// A board's own state, one per tab showing the canvas: the selection, the selection
/// rectangle or the lasso being dragged and the snapping guides of a move (canvas points), and
/// the drawing tools ([InkTools]).
class BoardState extends ChangeNotifier with InkTools {
  CanvasSelection _selection = CanvasSelection.none;
  String? _editing, _hovered;
  LabelTarget? _labelEditing;
  Pull? _pull;
  CanvasRect? _marquee;
  List<CanvasPoint>? _lasso;
  List<CanvasSnapGuide> _guides = const [];

  /// Which text cards have more text than room, and which show all of it.
  final overflow = CardOverflow();

  @override
  void dispose() {
    overflow.dispose();
    super.dispose();
  }

  // A drawing tool draws over everything: the selection goes (the toolbar shows the tools, not
  // the selection's page; drawing and erasing change strokes' places in their drawings).
  @override
  void toolChanged(CanvasTool tool) {
    if (tool.isDrawing) _selection = CanvasSelection.none;
  }

  CanvasSelection get selection => _selection;
  CanvasRect? get marquee => _marquee;

  /// Whether the one selected card shows all its text (More): it has no handles then, its own
  /// size isn't the one seen.
  bool get openAlone => _selection.count == 1 && _selection.nodes.any(overflow.isOpen);

  /// The text card whose text is being edited in place.
  String? get editing => _editing;

  set editing(String? id) {
    if (id == _editing) return;
    _editing = id;
    notifyListeners();
  }

  /// The arrow label or group name being typed.
  LabelTarget? get labelEditing => _labelEditing;

  set labelEditing(LabelTarget? target) {
    if (target == _labelEditing) return;
    _labelEditing = target;
    notifyListeners();
  }

  /// The card or group under the mouse (its side dots show).
  String? get hovered => _hovered;

  set hovered(String? id) {
    if (id == _hovered) return;
    _hovered = id;
    notifyListeners();
  }

  /// The arrow being pulled.
  Pull? get pull => _pull;

  set pull(Pull? value) {
    if (identical(value, _pull)) return;
    _pull = value;
    notifyListeners();
  }

  List<CanvasSnapGuide> get guides => _guides;

  set selection(CanvasSelection value) {
    if (value == _selection) return;
    _selection = value;
    // The toolbar shows the selection's page: the pen's panel goes.
    if (!value.isEmpty) closeStyling();
    notifyListeners();
  }

  /// A tap on a card: it alone, or ([extending]) added to or taken out of the selection.
  void selectNode(String id, {bool extending = false}) {
    if (!extending) {
      selection = CanvasSelection(nodes: {id});
      return;
    }
    final nodes = {..._selection.nodes};
    if (!nodes.remove(id)) nodes.add(id);
    selection = CanvasSelection(nodes: nodes, edges: _selection.edges, strokes: _selection.strokes);
  }

  /// A tap on a stroke: it alone, or ([extending]) added to or taken out of the selection (a
  /// drawing selected whole gives its other strokes). A drawing's every stroke is the drawing.
  void selectStroke(CanvasDoc doc, StrokeRef ref, {bool extending = false}) {
    if (!extending) {
      selection = CanvasSelection(strokes: {ref}).whole(doc);
      return;
    }
    final nodes = {..._selection.nodes}, strokes = {..._selection.strokes};
    if (nodes.remove(ref.node)) strokes.addAll(doc.strokesOf(ref.node));
    if (!strokes.remove(ref)) strokes.add(ref);
    selection = CanvasSelection(nodes: nodes, edges: _selection.edges, strokes: strokes).whole(doc);
  }

  void selectEdge(String id, {bool extending = false}) {
    if (!extending) {
      selection = CanvasSelection(edges: {id});
      return;
    }
    final edges = {..._selection.edges};
    if (!edges.remove(id)) edges.add(id);
    selection = CanvasSelection(nodes: _selection.nodes, edges: edges, strokes: _selection.strokes);
  }

  /// Whether the stroke of [hit] (or its card or drawing, for another hit) is selected.
  bool holds(NodeHit hit) => switch (hit) {
    StrokeHit(:final stroke) => _selection.strokes.contains(stroke) || _selection.nodes.contains(hit.id),
    _ => _selection.nodes.contains(hit.id),
  };

  void clear() => selection = CanvasSelection.none;

  void selectAll(CanvasDoc doc) => selection = CanvasSelection(
    nodes: {for (final n in doc.nodes) n.id},
    edges: {for (final e in doc.edges) e.id},
  );

  set marquee(CanvasRect? value) {
    if (value == _marquee) return;
    _marquee = value;
    notifyListeners();
  }

  /// The lasso's points while it is drawn (canvas points).
  List<CanvasPoint>? get lasso => _lasso;

  set lasso(List<CanvasPoint>? value) {
    if (identical(value, _lasso)) return;
    _lasso = value;
    notifyListeners();
  }

  set guides(List<CanvasSnapGuide> value) {
    if (listEquals(value, _guides)) return;
    _guides = value;
    notifyListeners();
  }
}
