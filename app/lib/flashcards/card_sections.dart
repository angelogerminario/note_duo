import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// The sections a new card can go to, one [picked], and + for a new one: a row that scrolls sideways
/// under a finger, lines of them where there is a pointer. A null name is the cards above any
/// heading. Keys: `card-section-<index>`, `card-section-new`.
class CardSections extends StatefulWidget {
  const CardSections({
    super.key,
    required this.sections,
    required this.picked,
    required this.onPick,
    required this.onNew,
  });

  final List<String?> sections;
  final int picked;
  final ValueChanged<int> onPick;
  final VoidCallback onNew;

  @override
  State<CardSections> createState() => _CardSectionsState();
}

class _CardSectionsState extends State<CardSections> {
  final _pickedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(CardSections old) {
    super.didUpdateWidget(old);
    if (old.picked != widget.picked) _show();
  }

  /// The picked one in view, once laid out.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final picked = _pickedKey.currentContext;
    if (picked == null || !mounted || !context.isTouch) return;
    Scrollable.ensureVisible(picked, alignment: 0.5, duration: context.glide).ignore();
  });

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final pills = [
      for (final (i, name) in widget.sections.indexed)
        KeyedSubtree(
          key: i == widget.picked ? _pickedKey : null,
          child: PickPill(
            key: Key('card-section-$i'),
            label: name ?? 'Cards',
            picked: i == widget.picked,
            onPress: () => widget.onPick(i),
          ),
        ),
      PickPill(
        key: const Key('card-section-new'),
        icon: AppIcons.add,
        semanticsLabel: 'New Section',
        onPress: widget.onNew,
      ),
    ];
    if (!context.isTouch) return Wrap(spacing: gap, runSpacing: gap, children: pills);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(spacing: gap, children: pills),
    );
  }
}
