import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart' show IndexQueries;

import '../design/design.dart';
import '../services/services.dart';

/// When the note at a path last changed, from the index (null until it has it).
final noteEditedProvider = StreamProvider.autoDispose.family<DateTime?, VaultPath>((ref, path) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(null);
  return watchIndex(ref, session.index, (index) => index.modifiedDate(path), null);
});

/// "Edited 8 minutes ago" for the note at [path] ([short]: "8 min"), after [before]; it goes on
/// counting as time passes. [before] alone until the index knows the note.
class EditedText extends ConsumerStatefulWidget {
  const EditedText({super.key, required this.path, this.before, this.short = false, this.style});

  final VaultPath path;
  final String? before;
  final bool short;
  final TextStyle? style;

  @override
  ConsumerState<EditedText> createState() => _EditedTextState();
}

class _EditedTextState extends ConsumerState<EditedText> {
  late final Timer _minute = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _minute;
  }

  @override
  void dispose() {
    _minute.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final edited = ref.watch(noteEditedProvider(widget.path)).value;
    return Text(
      [
        ?widget.before,
        if (edited != null) 'Edited ${relativeTime(edited, DateTime.now(), short: widget.short)}',
      ].join(' · '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: widget.style,
    );
  }
}
