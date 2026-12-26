import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A file another app gave Note Duo (its share sheet's Open in Note Duo), copied where the app
/// may read it until it is saved in a vault or let go. `original`: where it was, when it is a file
/// on this device.
typedef IncomingFile = ({String name, String path, int size, String? original});

/// Files other apps hand over. iPhone and iPad (`IncomingFiles` in `ios/Runner/FileViews.swift`,
/// the app's document types in its Info.plist); the other systems have none yet. Tests use a fake.
abstract interface class IncomingFiles {
  /// Calls `arrived` when files come while the app runs; null: no more.
  void listen(void Function()? arrived);

  /// The files that came since the last time.
  Future<List<IncomingFile>> take();

  Future<Uint8List> read(IncomingFile file);

  /// Removes the copy.
  Future<void> discard(IncomingFile file);
}

final incomingFilesPortProvider = Provider<IncomingFiles>((ref) => const ChannelIncomingFiles());

final class ChannelIncomingFiles implements IncomingFiles {
  const ChannelIncomingFiles();

  static const _channel = MethodChannel('noteduo/incoming');

  @override
  void listen(void Function()? arrived) => _channel.setMethodCallHandler(
    arrived == null
        ? null
        : (call) async {
            if (call.method == 'arrived') arrived();
          },
  );

  @override
  Future<List<IncomingFile>> take() async {
    if (!Platform.isIOS) return const [];
    try {
      final files = await _channel.invokeListMethod<Map<Object?, Object?>>('take') ?? const [];
      return [
        for (final f in files)
          (
            name: f['name']! as String,
            path: f['path']! as String,
            size: f['size']! as int,
            original: f['original'] as String?,
          ),
      ];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<Uint8List> read(IncomingFile file) => File(file.path).readAsBytes();

  @override
  Future<void> discard(IncomingFile file) async {
    try {
      // Each copy has a folder of its own.
      await File(file.path).parent.delete(recursive: true);
    } on FileSystemException {
      // Gone already.
    }
  }
}

/// The files that came and wait to be saved: they stay while a vault opens, is unlocked or is
/// changed for another.
final incomingFilesProvider = NotifierProvider<IncomingQueue, List<IncomingFile>>(IncomingQueue.new);

class IncomingQueue extends Notifier<List<IncomingFile>> {
  IncomingFiles get _port => ref.read(incomingFilesPortProvider);

  @override
  List<IncomingFile> build() {
    final port = ref.watch(incomingFilesPortProvider)..listen(_take);
    ref.onDispose(() => port.listen(null));
    // Those that opened the app.
    Future.microtask(_take).ignore();
    return const [];
  }

  Future<void> _take() async {
    final files = await _port.take();
    if (files.isNotEmpty && ref.mounted) state = [...state, ...files];
  }

  /// [files] are saved, or not wanted: their copies go.
  Future<void> done(List<IncomingFile> files) async {
    state = [
      for (final f in state)
        if (!files.contains(f)) f,
    ];
    for (final file in files) {
      await _port.discard(file);
    }
  }
}
