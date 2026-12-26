import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:pdf_ink/pdf_ink.dart';

import '../ink/ink_tool.dart';
import '../ink/ink_tools.dart';

/// A PDF view's own state, one per tab: the drawing tools ([InkTools]; Select is View, which
/// reads: fingers and the Pencil scroll and zoom), the strokes the lasso selected (page →
/// their ids) and the lasso being drawn (view points).
class PdfTools extends ChangeNotifier with InkTools {
  Map<int, Set<String>> _selected = const {};
  List<Offset>? _lasso;
  bool _writing = false;

  /// Whether the tools are out. A PDF opens to read, with the pen's button alone; the pen picked
  /// there brings the bar, Done puts it away (and the tool down).
  bool get writing => _writing;

  void write() {
    _writing = true;
    tool = CanvasTool.pen;
    notifyListeners();
  }

  void read() {
    _writing = false;
    _selected = const {};
    closeStyling();
    tool = CanvasTool.select;
    notifyListeners();
  }

  Map<int, Set<String>> get selected => _selected;
  bool get hasSelection => _selected.values.any((ids) => ids.isNotEmpty);

  set selected(Map<int, Set<String>> value) {
    if (mapEquals(value, _selected)) return;
    _selected = value;
    if (hasSelection) closeStyling();
    notifyListeners();
  }

  void clearSelection() => selected = const {};

  /// Whether [ink] on [page] is selected.
  bool isSelected(int page, PdfInk ink) => _selected[page]?.contains(ink.id) ?? false;

  /// The lasso's points while it is drawn.
  List<Offset>? get lasso => _lasso;

  set lasso(List<Offset>? value) {
    _lasso = value;
    notifyListeners();
  }

  /// Another tool drops the selection.
  @override
  void toolChanged(CanvasTool tool) {
    if (tool != CanvasTool.lasso) _selected = const {};
  }
}
