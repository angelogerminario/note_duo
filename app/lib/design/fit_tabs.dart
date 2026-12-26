import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

import 'text_width.dart';

/// One of [FitTabs]' labels, its text's key for tests.
typedef TabLabel = ({String text, Key key});

/// forui's tabs with every label whole. Its bar is Material's, which pads each label by 16 a
/// side and, filling its width, gives the tabs equal shares: "Schedule" was cut to "Sche" and
/// "Calendars" wrapped. Here each tab is as wide as its label, the room left shared out evenly
/// (the bar scrolls when there is none, with a big text size). The bar alone: forui keeps room under
/// it for the pages it has none of here, which put it above the middle of its row.
class FitTabs extends StatelessWidget {
  const FitTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChange,
    this.width,
    this.maxWidth = double.infinity,
  });

  final List<TabLabel> labels;
  final int index;
  final ValueChanged<int> onChange;

  /// The bar's width; null: what its labels need, up to [maxWidth] (then it scrolls).
  final double? width;
  final double maxWidth;

  /// Material's tab label padding, both sides (`kTabLabelPadding`; forui doesn't change it).
  static const _labelPadding = 32.0;

  @override
  Widget build(BuildContext context) {
    final style = context.theme.tabsStyle;
    final text = style.labelTextStyle.resolve({context.platformVariant, FTabVariant.selected});
    final widths = [for (final l in labels) textWidth(context, l.text, text).ceilToDouble() + 1];
    final padding = style.padding.resolve(Directionality.of(context)).horizontal;
    final needed = widths.fold(0.0, (sum, w) => sum + w + _labelPadding) + padding;
    final total = width ?? math.min(needed, maxWidth);
    // Too narrow by a little: the words go into their padding, whole, before the bar scrolls.
    final extra = ((total - needed) / labels.length).floorToDouble().clamp(
      -_labelPadding / 2,
      double.infinity,
    );
    return SizedBox(
      width: total,
      child: FTabs(
        style: const .delta(spacing: 0),
        scrollable: true,
        control: .lifted(motion: tabsMotion, index: index, onChange: onChange),
        children: [
          for (final (i, l) in labels.indexed)
            FTabEntry(
              label: SizedBox(
                width: widths[i] + extra,
                child: OverflowBox(
                  maxWidth: math.max(widths[i], widths[i] + extra),
                  fit: OverflowBoxFit.deferToChild,
                  child: Text(l.text, key: l.key, maxLines: 1, textAlign: TextAlign.center),
                ),
              ),
              child: const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}
