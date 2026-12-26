import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/audio.dart';
import '../../platform/audio_waveform.dart';
import '../../services/services.dart';
import 'audio_playback.dart';
import 'file_card.dart';
import 'player_controls.dart';

/// An audio file's page (internal 1216): its waveform, the played part bright; its name, length,
/// type and folder; a scrubber with the time gone and the time left; 15 s back, play, 15 s on.
/// It plays the vault's own file, or in an encrypted vault a decrypted copy that goes with the
/// page (`ReadableFiles`); leaving the page stops it.
class AudioPage extends ConsumerStatefulWidget {
  const AudioPage({super.key, required this.path});

  final VaultPath path;

  @override
  ConsumerState<AudioPage> createState() => _AudioPageState();
}

class _AudioPageState extends ConsumerState<AudioPage> {
  late final _playback = AudioPlayback(ref.read(audioPortsProvider).player());
  Future<void> Function()? _done;
  List<double>? _bars;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final files = ref.read(readableFilesProvider);
    if (files == null) return _fail();
    final ReadableFile file;
    try {
      file = await files.open(widget.path);
    } on Object {
      return _fail();
    }
    if (!mounted) return unawaited(file.done());
    _done = file.done;
    if (!await _playback.open(file.path)) return _fail();
    if (!mounted) return;
    final shape = await ref
        .read(audioWaveformProvider)
        .read(file.path, count: WaveformView.count, length: _playback.length);
    if (mounted) setState(() => _bars = shape?.bars);
  }

  void _fail() {
    if (mounted) setState(() => _failed = true);
  }

  @override
  void dispose() {
    _playback.dispose();
    if (_done case final done?) unawaited(done());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.path;
    if (_failed) {
      return FileCard(
        key: const Key('audio-cant-play'),
        path: path,
        message: 'This recording can’t be played here.',
      );
    }
    final tokens = context.tokens, colors = context.theme.colors;
    return ColoredBox(
      color: colors.background,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: tokens.padding * 1.5, vertical: tokens.padding),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 520 * tokens.scaling),
            child: ListenableBuilder(
              listenable: _playback,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlaybackFrames(
                    playback: _playback,
                    builder: (context, progress, _) => SizedBox(
                      height: 112 * tokens.scaling,
                      child: WaveformView(
                        key: const Key('audio-waveform'),
                        bars: _bars,
                        progress: progress,
                        played: colors.primary,
                        rest: colors.mutedForeground.withValues(alpha: 0.35),
                        onSeek: _playback.isReady
                            ? (f) => unawaited(_playback.seek(_playback.length * f))
                            : null,
                      ),
                    ),
                  ),
                  SizedBox(height: tokens.gap * 3),
                  Text(
                    path.stem,
                    key: const Key('audio-name'),
                    style: context.text.heading,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: tokens.gap / 2),
                  Text(
                    audioDetails(path, _playback.isReady ? _playback.length : null),
                    key: const Key('audio-details'),
                    style: context.text.mutedSm,
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: tokens.gap * 3),
                  PlayerControls(playback: _playback),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "0:42 · m4a · Attachments": the length once known (rounded up, as the time left is at the
/// start), the type, the folder (none at the root).
String audioDetails(VaultPath path, Duration? length) => [
  if (length != null && length > Duration.zero) clockText(upToSecond(length)),
  if (path.extension.isNotEmpty) path.extension,
  if (path.parent case final folder? when !folder.isRoot) folder.name,
].join(' · ');
