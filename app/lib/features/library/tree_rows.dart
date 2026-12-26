import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Where each row of a list starts, for rows whose heights are known: the list finds the rows on
/// screen, and a row far away its place, without laying out the ones between.
class RowOffsets {
  RowOffsets(List<double> extents) : _starts = Float64List(extents.length + 1) {
    for (final (i, extent) in extents.indexed) {
      _starts[i + 1] = _starts[i] + extent;
    }
  }

  final Float64List _starts; // one more than the rows: the list's end

  int get length => _starts.length - 1;
  double get end => _starts.last;

  /// Where row [index] starts; past the last one, the list's end.
  double operator [](int index) => _starts[math.min(index, length)];

  double extentOf(int index) => this[index + 1] - this[index];

  /// The row at [offset]: the last that starts there or before (0 in an empty list).
  int rowAt(double offset) {
    var low = 0, high = length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_starts[mid] <= offset) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  /// The first row that reaches [offset] (the last one, when none does).
  int rowReaching(double offset) {
    var low = 0, high = math.max(0, length - 1);
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_starts[mid + 1] >= offset) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return low;
  }
}

/// A list of rows at [offsets], building those on screen. Flutter's own list of varied extents
/// adds the heights up again for each row it places; the tree has thousands.
class SliverRows extends SliverMultiBoxAdaptorWidget {
  const SliverRows({super.key, required super.delegate, required this.offsets});

  final RowOffsets offsets;

  @override
  RenderSliverRows createRenderObject(BuildContext context) =>
      RenderSliverRows(childManager: context as SliverMultiBoxAdaptorElement, offsets: offsets);

  @override
  void updateRenderObject(BuildContext context, RenderSliverRows renderObject) =>
      renderObject.offsets = offsets;
}

class RenderSliverRows extends RenderSliverFixedExtentBoxAdaptor {
  RenderSliverRows({required super.childManager, required RowOffsets offsets}) : _offsets = offsets;

  RowOffsets _offsets;
  set offsets(RowOffsets value) {
    if (identical(value, _offsets)) return;
    _offsets = value;
    markNeedsLayout();
  }

  @override
  double? get itemExtent => null;

  @override
  ItemExtentBuilder get itemExtentBuilder =>
      (index, _) => _offsets.extentOf(index);

  @override
  double indexToLayoutOffset(double itemExtent, int index) => _offsets[index];

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset, double itemExtent) => _offsets.rowAt(scrollOffset);

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset, double itemExtent) =>
      _offsets.rowReaching(scrollOffset);

  @override
  double estimateMaxScrollOffset(
    SliverConstraints constraints, {
    int? firstIndex,
    int? lastIndex,
    double? leadingScrollOffset,
    double? trailingScrollOffset,
  }) => _offsets.end;

  @override
  double computeMaxScrollOffset(SliverConstraints constraints, double itemExtent) => _offsets.end;
}
