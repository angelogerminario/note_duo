import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Calls [then] once a burst of [changes] has settled, [delay] after the last one, until [ref]
/// is disposed: a sync or a folder moved gives one re-read, not one per file.
void onSettledChanges<T>(
  Ref ref,
  Stream<T> changes,
  void Function() then, {
  Duration delay = const Duration(milliseconds: 300),
}) {
  Timer? later;
  final listening = changes.listen((_) {
    later?.cancel();
    later = Timer(delay, () {
      if (ref.mounted) then();
    });
  });
  ref.onDispose(() {
    later?.cancel();
    unawaited(listening.cancel());
  });
}
