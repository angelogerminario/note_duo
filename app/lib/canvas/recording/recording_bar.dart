import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../surface/toolbar_edge.dart';
import '../board/canvas_toolbar_dock.dart';
import 'canvas_recordings.dart';

/// The recordings' bar, a pill on the board's edge across from the toolbar: while recording, a
/// red dot, the time and Stop; while a recording is open in the player, play or pause, the time,
/// the scrubber, the length and close; a problem, in words, until closed. Nothing otherwise.
class RecordingBar extends ConsumerWidget {
  const RecordingBar({super.key, required this.recordings});

  final CanvasRecordings recordings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A phone's toolbar has a place of its own (the bottom, or the Duo's edge).
    final edge = CanvasToolbarDock.phoneEdge(context) ?? ref.watch(ToolbarEdge.preference.provider);
    final top = edge != ToolbarEdge.top, safe = MediaQuery.paddingOf(context);
    return Align(
      alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(top: top ? safe.top + 12 : 0, bottom: top ? 0 : safe.bottom + 12),
        child: ListenableBuilder(
          listenable: recordings,
          builder: (context, _) {
            final Widget? content = recordings.problem != null
                ? _Problem(recordings)
                : recordings.isRecording
                ? _Recording(recordings)
                : recordings.openRecording != null
                ? _Player(recordings)
                : null;
            return Appear(
              visible: content != null,
              child: content == null ? const SizedBox.shrink() : ToolbarPill(child: content),
            );
          },
        ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.recordings);

  final CanvasRecordings recordings;

  @override
  Widget build(BuildContext context) => Row(
    key: const Key('recording-problem'),
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 14, right: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Text(recordings.problem!.message, style: context.text.sm),
        ),
      ),
      ToolbarButton(
        key: const Key('recording-problem-close'),
        icon: const Icon(AppIcons.close),
        label: 'Close',
        onPress: recordings.dismissProblem,
      ),
    ],
  );
}

/// A red dot, the time recorded (each second) and Stop.
class _Recording extends StatefulWidget {
  const _Recording(this.recordings);

  final CanvasRecordings recordings;

  @override
  State<_Recording> createState() => _RecordingState();
}

class _RecordingState extends State<_Recording> {
  late final Timer _second;

  @override
  void initState() {
    super.initState();
    _second = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _second.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recordings = widget.recordings;
    return Row(
      key: const Key('recording-bar'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 14, right: 8),
          child: DecoratedBox(
            decoration: BoxDecoration(color: context.tokens.named.red, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 10),
          ),
        ),
        Text(
          clockText(recordings.elapsed),
          key: const Key('recording-time'),
          style: context.text.sm.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(width: 4),
        ToolbarButton(
          key: const Key('recording-stop'),
          icon: const Icon(FLucideIcons.square),
          label: 'Stop Recording',
          onPress: recordings.isBusy ? null : () => unawaited(recordings.stop()),
        ),
      ],
    );
  }
}

/// Play or pause, the time, the scrubber, the length, close.
class _Player extends StatelessWidget {
  const _Player(this.recordings);

  final CanvasRecordings recordings;

  @override
  Widget build(BuildContext context) {
    final style = context.text.sm.copyWith(
      color: context.theme.colors.mutedForeground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final length = recordings.length.inMilliseconds;
    return Row(
      key: const Key('player-bar'),
      mainAxisSize: MainAxisSize.min,
      children: [
        ToolbarButton(
          key: const Key('player-toggle'),
          icon: Icon(recordings.isPlaying ? FLucideIcons.pause : FLucideIcons.play),
          label: recordings.isPlaying ? 'Pause' : 'Play',
          onPress: () => unawaited(recordings.toggle()),
        ),
        // The time and the scrubber follow the player each frame.
        ListenableBuilder(
          listenable: recordings.frames,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                clockText(Duration(milliseconds: recordings.positionMs)),
                key: const Key('player-time'),
                style: style,
              ),
              SizedBox(
                width: 150,
                child: FSlider(
                  key: const Key('player-scrubber'),
                  control: .liftedContinuous(
                    value: FSliderValue(max: length == 0 ? 0 : recordings.positionMs / length),
                    onChange: (v) => unawaited(recordings.seek((v.max * length).round())),
                  ),
                  tooltipControls: const .disabled(),
                  semanticFormatterCallback: (v) =>
                      clockText(Duration(milliseconds: (v.max * length).round())),
                  semanticValueFormatterCallback: (v) =>
                      clockText(Duration(milliseconds: (v * length).round())),
                ),
              ),
              Text(clockText(recordings.length), style: style),
            ],
          ),
        ),
        ToolbarButton(
          key: const Key('player-close'),
          icon: const Icon(AppIcons.close),
          label: 'Close Player',
          onPress: () => unawaited(recordings.close()),
        ),
      ],
    );
  }
}
