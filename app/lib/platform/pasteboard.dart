import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Dart side of the `pasteboard` channel (internal PLAN §5.5; ios/Runner/Pasteboard.swift,
// macos/Runner/Pasteboard.swift): the images and files on the pasteboard, which Flutter's
// Clipboard (text only) can't read, for a paste as embeds (internal PARITY M40).

/// An image or a file from the pasteboard: its name when the source gave one (a file copied in
/// Files or Finder), else null; [extension] from its type.
final class PastedFile {
  const PastedFile({required this.bytes, required this.extension, this.name, this.isImage = false});

  /// One of the channels' `{bytes, extension, image, name?}` (pasteboard, drop).
  factory PastedFile.fromChannel(Map<Object?, Object?> m) => PastedFile(
    bytes: m['bytes']! as Uint8List,
    name: m['name'] as String?,
    extension: m['extension'] as String? ?? 'bin',
    isImage: m['image'] == true,
  );

  final Uint8List bytes;
  final String? name;
  final String extension;
  final bool isImage;

  /// Its name in the vault: its own, else Obsidian's `Pasted image 20261124153000.png`.
  String fileName(DateTime now) => nameFor(name, extension, isImage: isImage, now: now);

  static String nameFor(String? name, String extension, {required bool isImage, required DateTime now}) {
    final own = name?.trim() ?? '';
    if (own.isNotEmpty) return own.contains('.') ? own : '$own.$extension';
    return '${isImage ? 'Pasted image' : 'Pasted file'} ${stamp(now)}.$extension';
  }

  /// [now] as a name's time stamp, as Obsidian writes it: `20261124153000`.
  static String stamp(DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}

abstract interface class Pasteboard {
  /// Whether the pasteboard holds an image or a file and no text (asks nothing of the user).
  Future<bool> hasFiles();

  /// Its images and files; iOS may ask the user to allow the paste.
  Future<List<PastedFile>> files();
}

final pasteboardProvider = Provider<Pasteboard>((ref) => const ChannelPasteboard());

final class ChannelPasteboard implements Pasteboard {
  const ChannelPasteboard();

  static const _channel = MethodChannel('noteduo/pasteboard');

  @override
  Future<bool> hasFiles() async {
    try {
      return await _channel.invokeMethod<bool>('hasFiles') ?? false;
    } on MissingPluginException {
      return false; // a platform without the channel
    }
  }

  @override
  Future<List<PastedFile>> files() async {
    try {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>('files') ?? const [];
      return [for (final m in list) PastedFile.fromChannel(m)];
    } on MissingPluginException {
      return const [];
    }
  }
}
