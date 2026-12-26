import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';

/// How a recent note's kind shows on Home: its icon, what it is called, and a colour of its own (a
/// note's is the accent).
typedef RecentKind = ({IconData icon, String label, Color color});

RecentKind recentKind(BuildContext context, VaultPath path) {
  if (NoteKinds.of(context)[path] case final kind?) {
    return (icon: kind.icon, label: kind.label, color: kind.color(context));
  }
  if (NoteKinds.of(context).papers.contains(path)) {
    return (icon: AppIcons.paper, label: 'Paper', color: context.tokens.named.purple);
  }
  return (
    icon: itemIcon(path.kind),
    label: kindLabel(path.kind),
    color: path.kind == VaultItemKind.canvas ? context.tokens.named.purple : context.theme.colors.primary,
  );
}
