import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_build.dart';

/// Whether Settings › About shows the developer's rows: not in the App Store's build (internal 1958).
final developerRowsProvider = Provider<bool>((ref) => !storeBuild);

/// The developer's switch in Settings › About: a new vault made on this device is filled with
/// the test vault's files (`test_vault.dart`). Kept until the app quits, not saved: it can't surprise anyone later.
final generatedNotesProvider = NotifierProvider<GeneratedNotes, bool>(GeneratedNotes.new);

class GeneratedNotes extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on;
}
