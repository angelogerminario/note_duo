import 'package:flutter/widgets.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import 'changed_text.dart';
import 'sync_words.dart';

/// Whose the two versions are, over their columns ([beside]) or in two rows, each with Keep All.
class ConflictHeads extends StatelessWidget {
  const ConflictHeads({
    super.key,
    required this.beside,
    required this.here,
    required this.there,
    required this.arrived,
    required this.onKeepAll,
  });

  final bool beside;
  final String here, there;
  final String? arrived;
  final ValueChanged<ConflictKeep> onKeepAll;

  @override
  Widget build(BuildContext context) {
    Widget head(String device, String? detail, ConflictKeep keep) => Row(
      spacing: context.tokens.gap,
      children: [
        Icon(deviceIcon(device), size: context.text.md.fontSize),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: device, style: context.text.sm.semiBold),
                if (detail != null) TextSpan(text: '  $detail', style: context.text.mutedXs),
              ],
            ),
          ),
        ),
        FButton(
          key: Key('conflict-all-${keep.name}'),
          variant: .ghost,
          size: .sm,
          mainAxisSize: .min,
          semanticsLabel: 'Keep all from $device',
          onPress: () => onKeepAll(keep),
          child: const Text('Keep All'),
        ),
      ],
    );
    return _Two(
      beside: beside,
      first: head(here, null, ConflictKeep.mine),
      second: head(there, arrived, ConflictKeep.theirs),
    );
  }
}

/// Two things in equal columns, or one over the other.
class _Two extends StatelessWidget {
  const _Two({required this.beside, required this.first, required this.second});

  final bool beside;
  final Widget first, second;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    if (!beside) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: [first, second]);
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 1.5,
        children: [
          Expanded(child: first),
          Expanded(child: second),
        ],
      ),
    );
  }
}

/// A place where the versions differ: both, the one kept framed in the primary colour and ticked. A
/// tap on a version keeps that one alone; on its box, it beside the other. One is always kept.
class ConflictPlace extends StatelessWidget {
  const ConflictPlace({
    super.key,
    required this.id,
    required this.changes,
    required this.beside,
    required this.here,
    required this.there,
    required this.keep,
    required this.onKeep,
  });

  final String id;
  final TextChanges changes;
  final bool beside;
  final String here, there;
  final ConflictKeep keep;
  final ValueChanged<ConflictKeep> onKeep;

  @override
  Widget build(BuildContext context) {
    final raw = rawLines(changes.lines);
    Widget version(ConflictKeep side, String device) {
      final after = side == ConflictKeep.theirs;
      final other = after ? ConflictKeep.mine : ConflictKeep.theirs;
      return _Version(
        id: '${side.name}-$id',
        device: device,
        named: !beside,
        tint: after ? context.tokens.named.purple : context.theme.colors.primary,
        after: after,
        lines: [
          for (final (i, line) in changes.lines.indexed)
            if (line.side(after: after) case final own?) (own, raw[i]),
        ],
        kept: keep == side || keep == ConflictKeep.both,
        onKeep: () => onKeep(side),
        onTick: () => onKeep(keep == side ? side : (keep == other ? ConflictKeep.both : other)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap / 2,
      children: [
        _Two(
          beside: beside,
          first: version(ConflictKeep.mine, here),
          second: version(ConflictKeep.theirs, there),
        ),
        if (changes.isEmpty) Text('Only the line breaks differ here.', style: context.text.mutedXs),
      ],
    );
  }
}

class _Version extends StatefulWidget {
  const _Version({
    required this.id,
    required this.device,
    required this.named,
    required this.tint,
    required this.after,
    required this.lines,
    required this.kept,
    required this.onKeep,
    required this.onTick,
  });

  final String id, device;

  /// Whether the device's name is in the box (no column has it).
  final bool named;
  final Color tint;
  final bool after;
  final List<(ChangedLine, bool raw)> lines;
  final bool kept;
  final VoidCallback onKeep, onTick;

  @override
  State<_Version> createState() => _VersionState();
}

class _VersionState extends State<_Version> {
  /// A longer version shows this many lines until asked for the rest.
  static const _most = 40;

  var _all = false;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, colors = context.theme.colors;
    final lines = widget.lines, kept = widget.kept;
    final shown = _all || lines.length <= _most + 5 ? lines : lines.take(_most).toList();
    return FTappable(
      key: Key('conflict-keep-${widget.id}'),
      selected: kept,
      semanticsLabel: 'Keep the version from ${widget.device}',
      onPress: () => pickWithTap(context, widget.onKeep),
      child: Container(
        constraints: BoxConstraints(minHeight: 64 * context.tokens.scaling),
        padding: EdgeInsetsDirectional.only(start: gap * 1.5, top: gap / 2, bottom: gap * 1.5),
        decoration: BoxDecoration(
          borderRadius: context.theme.style.borderRadius.md,
          // The frame's extra width goes inwards: a version picked doesn't move the text.
          border: Border.all(color: kept ? colors.primary : colors.border, width: kept ? 2 : 1),
        ),
        child: Padding(
          padding: EdgeInsets.all(kept ? 0 : 1),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: gap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.named) Text(widget.device, style: context.text.mutedXs.semiBold),
                      if (lines.isEmpty) Text('Not in this version', style: context.text.mutedSm),
                      for (final (line, raw) in shown)
                        ChangedLineText(line, raw: raw, tint: widget.tint, after: widget.after),
                      if (shown.length < lines.length)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FButton(
                            key: Key('conflict-more-${widget.id}'),
                            variant: .outline,
                            size: .sm,
                            mainAxisSize: .min,
                            onPress: () => setState(() => _all = true),
                            child: Text('Show ${lines.length - shown.length} More Lines'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              _Tick(id: widget.id, device: widget.device, kept: kept, onPress: widget.onTick),
            ],
          ),
        ),
      ),
    );
  }
}

/// A version's box, big enough to hit beside its text.
class _Tick extends StatelessWidget {
  const _Tick({required this.id, required this.device, required this.kept, required this.onPress});

  final String id, device;
  final bool kept;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => FTappable(
    key: Key('conflict-tick-$id'),
    selected: kept,
    semanticsLabel: 'Tick the version from $device',
    onPress: () => pickWithTap(context, onPress),
    child: SizedBox.square(
      dimension: context.isTouch ? 44 : 34,
      child: Center(
        child: IgnorePointer(
          child: ExcludeSemantics(child: FCheckbox(value: kept, onChange: (_) {})),
        ),
      ),
    ),
  );
}

/// Where a place is in the note: the last line before the place that follows ([after]) and the first
/// after the one that ended ([before]), with a sign for what lies between.
class LinesAround extends StatelessWidget {
  const LinesAround(this.text, {super.key, required this.before, required this.after});

  final String text;

  /// Whether a place comes before this text, and after it.
  final bool before, after;

  @override
  Widget build(BuildContext context) {
    final lines = [
      for (final line in text.split(RegExp(r'\r\n|\r|\n')))
        if (line.trim().isNotEmpty) line,
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    final shown = [
      if (before) lines.first,
      if (before && after && lines.length > 2) '⋯',
      if (after && !(before && lines.length == 1)) lines.last,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in shown)
          Text(
            line,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.mutedSm.copyWith(height: 1.5),
          ),
      ],
    );
  }
}
