import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

/// A page whose name is to be typed at once (a new note, internal 1167): its name field, once
/// built, takes the focus with the name selected and clears the ask.
final nameEditProvider = NotifierProvider<NameEdit, VaultPath?>(NameEdit.new);

class NameEdit extends Notifier<VaultPath?> {
  @override
  VaultPath? build() => null;

  void ask(VaultPath path) => state = path;

  /// Whether [path]'s name was asked for; the ask is then done.
  bool take(VaultPath path) {
    if (state != path) return false;
    state = null;
    return true;
  }
}
