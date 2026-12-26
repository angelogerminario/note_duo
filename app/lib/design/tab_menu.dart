import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

import 'app_icons.dart';
import 'shell_tokens.dart';

/// Whether menus offer "Open in New Tab": not on a phone, which has no tabs (internal 1183).
bool offersTabs(BuildContext context) => !ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);

/// "Open in New Tab", worded and drawn the same in every menu that has it.
MenuAction openInNewTabItem(VoidCallback onPress, {Key? key}) =>
    MenuAction(key: key, icon: AppIcons.add, title: 'Open in New Tab', onPress: onPress);
