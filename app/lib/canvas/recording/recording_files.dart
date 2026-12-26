import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:path_provider/path_provider.dart';
import 'package:vault/vault.dart';

import '../../platform/audio.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import '../document/canvas_document_provider.dart';
import 'canvas_recordings.dart';

/// The files of recordings: the audio being recorded on the device, kept in the canvas's
/// attachment folder when it stops; a vault's audio copied to the device to be played.
abstract interface class RecordingFiles {
  /// A path on the device for a file named [name] while it is recorded.
  Future<String> scratch(String name);

  /// Moves the file at [file] into the attachment folder of [beside] (the canvas) as [name]
  /// (made unique); its path there.
  Future<VaultPath> keep(String file, String name, {required VaultPath beside});

  /// A path on the device the player can read [path] at.
  Future<String> playable(VaultPath path);
}

final recordingFilesProvider = Provider.autoDispose<RecordingFiles?>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  final actions = ref.watch(noteActionsProvider);
  return session == null || actions == null ? null : VaultRecordingFiles(session.vault, actions);
});

final class VaultRecordingFiles implements RecordingFiles {
  VaultRecordingFiles(this.vault, this.actions);

  final Vault vault;
  final NoteActions actions;

  Future<Directory> _folder(String name) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/$name');
    await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<String> scratch(String name) async => '${(await _folder('Recordings')).path}/$name';

  @override
  Future<VaultPath> keep(String file, String name, {required VaultPath beside}) async {
    final local = File(file);
    final saved = await actions.saveAttachments([
      (relativePath: name, bytes: await local.readAsBytes()),
    ], beside: beside);
    await local.delete();
    return saved.single;
  }

  @override
  Future<String> playable(VaultPath path) async {
    final copy = File(
      '${(await _folder('Playing')).path}/${path.value.hashCode.toRadixString(16)}-${path.name}',
    );
    await copy.writeAsBytes(await vault.readBytes(path), flush: true);
    return copy.path;
  }
}

/// An open canvas's recordings, kept while it is in a tab; a recording going on when its last
/// tab closes is stopped and kept first (its card added).
final canvasRecordingsProvider = Provider.autoDispose.family<CanvasRecordings?, VaultPath>((ref, path) {
  final document = ref.watch(canvasDocumentProvider(path)).value;
  final files = ref.watch(recordingFilesProvider);
  if (document == null || files == null) return null;
  final recordings = CanvasRecordings(document: document, ports: ref.read(audioPortsProvider), files: files);
  KeepAliveLink? link;
  ref.listen(
    workspaceProvider.select((w) => w.value?.allTabs.any((t) => t.destination.path == path) ?? false),
    (_, inATab) {
      if (inATab) {
        link ??= ref.keepAlive();
      } else if (link case final kept?) {
        link = null;
        if (!recordings.isRecording) return kept.close();
        recordings.stop().whenComplete(kept.close).ignore();
      }
    },
    fireImmediately: true,
  );
  ref.onDispose(recordings.dispose);
  return recordings;
});
