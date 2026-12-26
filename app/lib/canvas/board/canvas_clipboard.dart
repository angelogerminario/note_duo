import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';

import 'board_commands.dart';

/// What the clipboard holds for a board.
sealed class CanvasPaste {
  const CanvasPaste();
}

/// Cards copied on a board of this app.
final class FragmentPaste extends CanvasPaste {
  const FragmentPaste(this.fragment);
  final CanvasDoc fragment;
}

/// Text from anywhere (a web address becomes a web card).
final class TextPaste extends CanvasPaste {
  const TextPaste(this.text);
  final String text;
}

/// Copied cards. Flutter's clipboard holds text only, so the system clipboard gets the cards' text
/// (what other apps paste) and the cards stay here; a paste gives them back while the clipboard
/// still holds that text.
class CanvasClipboard {
  ({String text, CanvasDoc fragment})? _copied;

  Future<void> copy(CanvasDoc fragment) async {
    final text = clipboardTextOf(fragment);
    _copied = (text: text, fragment: fragment);
    await Clipboard.setData(ClipboardData(text: text));
  }

  Future<CanvasPaste?> read() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (_copied case (text: final copied, :final fragment) when copied == text) {
      return FragmentPaste(fragment);
    }
    // Windows' apps copy lines with CRLF; a canvas has plain ones.
    return text.trim().isEmpty ? null : TextPaste(text.replaceAll('\r\n', '\n'));
  }
}

/// One clipboard for all boards (cards copied on one canvas paste on another).
final canvasClipboardProvider = Provider<CanvasClipboard>((ref) => CanvasClipboard());
