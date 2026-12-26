import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'audio_playback.dart';

/// [builder] with how much has played (0–1) and where it is, each frame while it plays.
class PlaybackFrames extends StatefulWidget {
  const PlaybackFrames({super.key, required this.playback, required this.builder});

  final AudioPlayback playback;
  final Widget Function(BuildContext context, double progress, Duration at) builder;

  @override
  State<PlaybackFrames> createState() => _PlaybackFramesState();
}

class _PlaybackFramesState extends State<PlaybackFrames> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    widget.playback.addListener(_follow);
    _run();
  }

  void _follow() {
    _run();
    setState(() {}); // where it is now (a seek, a pause)
  }

  void _run() {
    if (widget.playback.isPlaying && !_ticker.isActive) {
      _ticker.start();
    } else if (!widget.playback.isPlaying && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    widget.playback.removeListener(_follow);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final at = widget.playback.position, length = widget.playback.length;
    final progress = length > Duration.zero ? at.inMilliseconds / length.inMilliseconds : 0.0;
    return widget.builder(context, progress, at);
  }
}

/// What a recording and a video are played with: a scrubber with the time gone and the time left;
/// 15 s back, play, 15 s on.
class PlayerControls extends StatelessWidget {
  const PlayerControls({super.key, required this.playback});

  final AudioPlayback playback;

  /// Plays or pauses, felt.
  static void toggle(BuildContext context, AudioPlayback playback) {
    context.theme.hapticFeedback.lightImpact().ignore();
    unawaited(playback.toggle());
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: context.tokens.gap * 2,
    children: [
      PlaybackFrames(playback: playback, builder: _scrubber),
      ListenableBuilder(listenable: playback, builder: (context, _) => _buttons(context)),
    ],
  );

  Widget _scrubber(BuildContext context, double progress, Duration at) {
    final length = playback.length;
    final style = context.text.mutedXs.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    String time(double f) => clockText(length * f);
    return Column(
      children: [
        FSlider(
          key: const Key('audio-scrubber'),
          enabled: playback.isReady && length > Duration.zero,
          control: .liftedContinuous(
            value: FSliderValue(max: progress.clamp(0.0, 1.0)),
            onChange: (v) => unawaited(playback.seek(length * v.max)),
          ),
          tooltipControls: const .disabled(),
          semanticFormatterCallback: (v) => time(v.max),
          semanticValueFormatterCallback: time,
        ),
        Row(
          children: [
            Text(clockText(at), key: const Key('audio-elapsed'), style: style),
            const Spacer(),
            // Rounded up: the time gone and the time left add up to the length.
            Text('−${clockText(upToSecond(length - at))}', key: const Key('audio-remaining'), style: style),
          ],
        ),
      ],
    );
  }

  Widget _buttons(BuildContext context) {
    final ready = playback.isReady;
    Widget skip(String key, IconData icon, String label, Duration by) => RoundButton(
      key: Key(key),
      icon: icon,
      badge: '15',
      variant: .ghost,
      diameter: 56,
      iconSize: 34,
      semanticsLabel: label,
      onPress: ready ? () => unawaited(playback.skip(by)) : null,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: context.tokens.gap * 4,
      children: [
        skip('audio-back', FLucideIcons.rotateCcw, 'Back 15 Seconds', -AudioPlayback.skipBy),
        RoundButton(
          key: const Key('audio-play'),
          icon: playback.isPlaying ? FLucideIcons.pause : FLucideIcons.play,
          variant: .primary,
          diameter: 72,
          iconSize: 30,
          semanticsLabel: playback.isPlaying ? 'Pause' : 'Play',
          onPress: ready ? () => toggle(context, playback) : null,
        ),
        skip('audio-forward', FLucideIcons.rotateCw, 'Forward 15 Seconds', AudioPlayback.skipBy),
      ],
    );
  }
}

/// [d] rounded up to a whole second.
Duration upToSecond(Duration d) => Duration(seconds: (d.inMilliseconds / 1000).ceil());
