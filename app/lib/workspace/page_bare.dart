import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the page of a history entry (by its id) shows alone on a phone, its bars away: a tap on a
/// picture or a PDF sets it, another brings them back.
final pageBareProvider = Provider.autoDispose.family<ValueNotifier<bool>, int>((ref, entryId) {
  final bare = ValueNotifier(false);
  ref.onDispose(bare.dispose);
  return bare;
});
