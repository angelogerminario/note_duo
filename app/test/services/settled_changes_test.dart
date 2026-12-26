// onSettledChanges: one call after a burst of changes, none once the provider is gone.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/settled_changes.dart';

void main() {
  test('a burst gives one call after it settles; none after the provider is disposed', () async {
    final changes = StreamController<int>.broadcast();
    var calls = 0;
    final watched = Provider.autoDispose<int>((ref) {
      onSettledChanges(ref, changes.stream, () => calls++, delay: const Duration(milliseconds: 20));
      return 0;
    });
    final container = ProviderContainer();
    final listening = container.listen(watched, (_, _) {});
    changes
      ..add(1)
      ..add(2)
      ..add(3);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(calls, 1);
    changes.add(4);
    listening.close();
    container.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(calls, 1);
    await changes.close();
  });
}
