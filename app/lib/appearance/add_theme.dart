import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import 'theme_adder.dart';
import 'theme_importer.dart';
import 'theme_pick.dart';

/// Add, after the themes: a theme from a file, a link or pasted ([importTheme]), then what became
/// of it. [context] is the page's.
Future<void> addTheme(BuildContext context, WidgetRef ref) async {
  final added = await importTheme(context);
  if (added == null || !context.mounted) return;
  final (:theme, :use) = added;
  final notice = keptThemeNotice(theme);
  if (use && ref.read(appearanceProvider).theme != 'vault:${theme.id}') {
    return pickTheme(context, ref, 'vault:${theme.id}', name: theme.name, notice: notice);
  }
  tellTheme(context, notice);
}

/// What happened to a theme, for a few seconds.
void tellTheme(BuildContext context, String notice) {
  if (!context.mounted) return;
  showFToast(
    context: context,
    title: Text(notice, key: const Key('theme-notice')),
  );
}
