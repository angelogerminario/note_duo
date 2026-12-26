import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/audio_waveform.dart';
import '../../services/services.dart';
import '../cards/card_strip.dart';
import 'canvas_recordings.dart';

/// The shape of a vault's sound for its card, read once while a card shows it; null when this
/// device can't read it (tried again when a card shows it next). An encrypted vault's file is
/// read from a copy that goes at once.
final audioShapeProvider = FutureProvider.autoDispose.family<AudioShape?, VaultPath>((ref, path) async {
  final files = ref.watch(readableFilesProvider);
  final port = ref.watch(audioWaveformProvider);
  if (files == null) return null;
  final link = ref.keepAlive();
  AudioShape? shape;
  try {
    final file = await files.open(path);
    try {
      shape = await port.read(file.path, count: AudioCardBody.bars);
    } finally {
      await file.done();
    }
  } on Object {
    shape = null; // not in the vault (yet)
  }
  if (shape == null) link.close();
  return shape;
}, retry: (_, _) => null);

/// An audio card's body on a board (CANVAS.md §4 "Recordings"): a round play button, the
/// sound's shape, filling as it plays, and its length (while it is open in the player: where
/// that is). A sound that can't be read has a flat line. The board's input takes the button's
/// taps ([audioPlayButton]); without [recordings] (a board in a note) it shows only.
class AudioCardBody extends ConsumerWidget {
  const AudioCardBody({super.key, required this.id, required this.path, required this.recordings});

  final String id;
  final VaultPath path;
  final CanvasRecordings? recordings;

  /// How many bars a card's shape has.
  static const bars = 44;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shape = ref.watch(audioShapeProvider(path)).value;
    final recordings = this.recordings;
    if (recordings == null) return _body(context, shape);
    return ListenableBuilder(
      listenable: recordings,
      builder: (context, _) => recordings.openRecording != id
          ? _body(context, shape)
          : ListenableBuilder(
              listenable: recordings.frames,
              builder: (context, _) => _body(context, shape, recordings),
            ),
    );
  }

  /// [open]: the player this sound is open in.
  Widget _body(BuildContext context, AudioShape? shape, [CanvasRecordings? open]) {
    final colors = context.theme.colors;
    final at = open == null ? null : Duration(milliseconds: open.positionMs);
    final length = open != null && open.length > Duration.zero ? open.length : shape?.length;
    final time = at ?? length;
    return LayoutBuilder(
      builder: (context, box) {
        final d = audioButtonSize(box.maxHeight);
        return Padding(
          padding: const EdgeInsets.only(left: audioButtonInset, right: 14),
          child: Row(
            children: [
              Container(
                key: ValueKey('audio-play-$id'),
                width: d,
                height: d,
                decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
                child: Icon(
                  open?.isPlaying ?? false ? FLucideIcons.pause : FLucideIcons.play,
                  size: d * 0.45,
                  color: colors.primaryForeground,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: d,
                  child: WaveformView(
                    bars: shape?.bars,
                    flatCount: bars,
                    progress: at == null || length == null || length == Duration.zero
                        ? 0
                        : at.inMilliseconds / length.inMilliseconds,
                    played: colors.primary,
                    rest: colors.mutedForeground.withValues(alpha: 0.45),
                  ),
                ),
              ),
              if (time != null && box.maxWidth > 160) ...[
                const SizedBox(width: 12),
                Text(
                  clockText(time),
                  key: ValueKey('audio-time-$id'),
                  maxLines: 1,
                  style: context.text.sm.copyWith(
                    color: colors.mutedForeground,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// How far the play button is from an audio card's left side, in canvas points.
const audioButtonInset = 16.0;

/// The play button's size in a body [height] tall.
double audioButtonSize(double height) => math.max(0, math.min(56, height * 0.6));

/// Whether [node] is an audio file's card.
bool isAudioCard(CanvasNode node) => switch (node.content) {
  FileContent(:final path) => VaultPath(path).kind == VaultItemKind.audio,
  _ => false,
};

/// Where an audio card's play button is, in canvas points at [scale]; null for another node.
CanvasRect? audioPlayButton(CanvasNode node, double scale) {
  if (!isAudioCard(node)) return null;
  final f = node.frame, strip = StripGeometry.of(f, scale), height = f.height - strip;
  final d = audioButtonSize(height);
  return CanvasRect(f.left + audioButtonInset, f.top + strip + (height - d) / 2, d, d);
}

/// The audio card whose play button is at [point] (with [slop] around it), the top one.
String? audioButtonAt(CanvasDoc doc, CanvasPoint point, double scale, {double slop = 0}) {
  for (final n in doc.nodes.reversed) {
    final button = audioPlayButton(n, scale);
    if (button != null && button.inset(-slop, -slop).contains(point)) return n.id;
  }
  return null;
}
