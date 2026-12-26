import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'light_morph.dart';
import 'menu_entry.dart' show MenuScope;
import 'sheets.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'touch.dart';

// A held thing's menu on a phone (a file's row): a sheet from the bottom, under the thumb, that says
// whose it is. The same groups as a menu's (menus.dart), which it is on a bigger screen.

/// What a menu is about, for the sheet's top: its [icon], [title] and a line under it ([about], asked
/// as the sheet opens).
class MenuSubject {
  const MenuSubject({required this.icon, required this.title, this.about});

  final Widget icon;
  final String title;
  final String Function()? about;
}

/// Whether the menu of something held is a sheet here: a phone, or the Duo folded.
bool menusAreSheets(BuildContext context) =>
    context.isTouch && Breakpoints.isCompact(MediaQuery.sizeOf(context).width);

/// [menu] in a sheet from the bottom, [subject] at its top. Its items close it as they close a menu;
/// a submenu is a page in it. The future completes as it goes.
Future<void> showMenuSheet(
  BuildContext context,
  MenuSubject subject,
  List<FItemGroupMixin> menu, {
  Key? key,
}) => showAppSheet<void>(
  context: context,
  builder: (_) => _MenuSheet(key: key ?? const Key('menu-sheet'), subject: subject, menu: menu),
);

class _MenuSheet extends StatefulWidget {
  const _MenuSheet({super.key, required this.subject, required this.menu});

  final MenuSubject subject;
  final List<FItemGroupMixin> menu;

  @override
  State<_MenuSheet> createState() => _MenuSheetState();
}

class _MenuSheetState extends State<_MenuSheet> {
  /// The submenus open, deepest last; [_page] numbers each page shown (its key).
  final _pages = <({String title, List<FItemGroupMixin> groups})>[];
  var _page = 0;
  var _closed = false;

  void _close() {
    if (_closed) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  void _push(String title, List<FItemGroupMixin> groups) => setState(() {
    _pages.add((title: title, groups: groups));
    _page++;
  });

  void _pop() => setState(() {
    if (_pages.isNotEmpty) _pages.removeLast();
    _page++;
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, page = _pages.lastOrNull;
    return MenuScope(
      onClose: _close,
      onSubmenu: _push,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(tokens.padding, tokens.gap, tokens.padding, tokens.gap / 2),
            child: _Subject(widget.subject),
          ),
          Flexible(
            child: LightMorphPages(
              child: FItemGroup.merge(
                key: ValueKey(_page),
                style: .delta(decoration: .value(const ShapeDecoration(shape: RoundedRectangleBorder()))),
                children: [
                  if (page != null)
                    FItemGroup(
                      children: [
                        FItem(
                          key: const Key('menu-back'),
                          prefix: const Icon(FLucideIcons.chevronLeft),
                          title: Text(page.title),
                          onPress: _pop,
                        ),
                      ],
                    ),
                  ...page?.groups ?? widget.menu,
                ],
              ),
            ),
          ),
          SizedBox(height: tokens.gap),
        ],
      ),
    );
  }
}

class _Subject extends StatelessWidget {
  const _Subject(this.subject);

  final MenuSubject subject;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      spacing: context.tokens.gap * 1.5,
      children: [
        subject.icon,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                subject.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.md.semiBold,
              ),
              if (subject.about case final about?)
                Text(about(), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.mutedXs),
            ],
          ),
        ),
      ],
    ),
  );
}
