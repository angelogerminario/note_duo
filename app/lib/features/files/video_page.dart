import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/video.dart';
import '../../services/services.dart';
import 'audio_playback.dart';
import 'file_card.dart';
import 'player_controls.dart';

/// A video's page: the picture, as large as the page has room for, and under it what a recording is
/// played with (`PlayerControls`); a tap on the picture or Space plays and pauses. It plays the
/// vault's own file, or in an encrypted vault a decrypted copy that goes with the page
/// (`ReadableFiles`); leaving the page stops it. A video this system can't play gets its card.
class VideoPage extends ConsumerStatefulWidget {
  const VideoPage({super.key, required this.path});

  final VaultPath path;

  @override
  ConsumerState<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends ConsumerState<VideoPage> {
  late final VideoPlayerPort _player = ref.read(videoPlayerProvider)();
  late final _playback = AudioPlayback(_player);
  final _focus = FocusNode(debugLabel: 'video');
  Future<void> Function()? _done;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
    // Space works at once when nothing else has the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = FocusManager.instance.primaryFocus;
      if (mounted && now != null && _focus.ancestors.contains(now)) _focus.requestFocus();
    });
  }

  Future<void> _open() async {
    final playback = _playback, files = ref.read(readableFilesProvider);
    if (files == null) return _fail();
    final ReadableFile file;
    try {
      file = await files.open(widget.path);
    } on Object {
      return _fail();
    }
    if (!mounted) return unawaited(file.done());
    _done = file.done;
    if (!await playback.open(file.path)) return _fail();
  }

  void _fail() {
    if (mounted) setState(() => _failed = true);
  }

  @override
  void dispose() {
    _playback.dispose();
    _focus.dispose();
    if (_done case final done?) unawaited(done());
    super.dispose();
  }

  void _toggle() {
    _focus.requestFocus();
    PlayerControls.toggle(context, _playback);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return FileCard(
        key: const Key('video-cant-play'),
        path: widget.path,
        message: 'This video can’t be played here.',
      );
    }
    final tokens = context.tokens, place = PhoneToolbarPlace.of(context);
    final strip = MediaQuery.viewPaddingOf(context), upright = place?.upright ?? false;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _toggle,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            unawaited(_playback.skip(-AudioPlayback.skipBy)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            unawaited(_playback.skip(AudioPlayback.skipBy)),
      },
      child: Focus(
        focusNode: _focus,
        child: ColoredBox(
          color: context.theme.colors.background,
          child: Padding(
            padding: EdgeInsets.only(
              left: upright ? strip.left : 0,
              right: upright ? strip.right : 0,
              bottom: place == null
                  ? MediaQuery.paddingOf(context).bottom + tokens.padding
                  : PhoneToolbarPlace.lowInset(context),
            ),
            child: Column(
              mainAxisAlignment: place == null ? MainAxisAlignment.center : MainAxisAlignment.start,
              children: [
                Flexible(
                  child: ListenableBuilder(listenable: _playback, builder: (context, _) => _picture()),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 560 * tokens.scaling),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.padding, vertical: tokens.gap * 2),
                    child: PlayerControls(playback: _playback),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _picture() {
    if (!_playback.isReady) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: FCircularProgress()),
      );
    }
    final size = _player.size;
    return Semantics(
      label: widget.path.stem,
      image: true,
      child: GestureDetector(
        key: const Key('video-picture'),
        onTap: _toggle,
        child: AspectRatio(aspectRatio: size.isEmpty ? 16 / 9 : size.aspectRatio, child: _player.view()),
      ),
    );
  }
}
