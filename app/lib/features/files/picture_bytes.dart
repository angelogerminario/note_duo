import 'dart:async';

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import '../../services/settled_changes.dart';

/// A picture's bytes, read through the vault; read again when the file changes.
final pictureBytesProvider = FutureProvider.autoDispose.family<Uint8List, VaultPath>((ref, path) async {
  final vault = ref.watch(openVaultProvider.select((s) => s.value?.vault));
  if (vault == null) return Uint8List(0);
  onSettledChanges(ref, vault.changes.where((c) => c is VaultModified && c.path == path), ref.invalidateSelf);
  return vault.readBytes(path);
}, retry: (_, _) => null);

/// A picture's width and height as it is drawn; null for one that can't be, or has none of its own (an SVG).
final pictureSizeProvider = FutureProvider.autoDispose.family<Size?, VaultPath>((ref, path) async {
  if (path.kind == VaultItemKind.drawing) return null;
  final bytes = await ref.watch(pictureBytesProvider(path).future);
  if (bytes.isEmpty) return null;
  final size = Completer<Size?>();
  // The page's own picture where it shows: it is decoded once.
  final stream = CappedImage.memory(bytes).resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener((info, _) {
    if (!size.isCompleted) size.complete(Size(info.image.width.toDouble(), info.image.height.toDouble()));
    info.dispose();
  }, onError: (_, _) => size.isCompleted ? null : size.complete(null));
  stream.addListener(listener);
  try {
    return await size.future;
  } finally {
    stream.removeListener(listener);
  }
}, retry: (_, _) => null);
