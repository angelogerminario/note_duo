import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'menu_style.dart';
import 'page_groups.dart';
import 'search_box.dart';
import 'sidebar_sections.dart';
import 'tokens.dart';

/// A search field that is part of a page (a phone's Home): all of [field]'s frame is the field, its
/// icon and its sides too. While it is typed in, or has words, it is a little shorter and a × stands
/// at its end, which leaves the search: the words go, then the focus.
class PageSearch extends StatelessWidget {
  const PageSearch({super.key, required this.focus, required this.text, required this.field});

  final RestingFocusNode focus;
  final TextEditingController text;
  final Widget field;

  /// The ×'s side, as high as the field.
  static const size = 44.0;

  void _leave() {
    text.clear();
    focus.unfocus();
  }

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    child: ListenableBuilder(
      listenable: Listenable.merge([focus, text]),
      builder: (context, field) {
        final on = focus.hasFocus || text.text.isNotEmpty;
        return Row(
          children: [
            Expanded(child: field!),
            if (on) _close(context),
          ],
        );
      },
      child: Listener(
        onPointerDown: (_) => focus.wake(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: focus.requestFocus,
          child: field,
        ),
      ),
    ),
  );

  Widget _close(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(start: context.tokens.gap),
    child: FTappable(
      key: const Key('search-leave'),
      semanticsLabel: 'Close search',
      onPress: _leave,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: PageGroups.fill(context),
          borderRadius: .all(context.tokens.capsule(size)),
        ),
        child: SizedBox.square(
          dimension: size,
          child: Icon(FLucideIcons.x, size: 20, color: context.theme.colors.foreground),
        ),
      ),
    ),
  );
}

/// Where a grouped page's rows ([sidebarInGroups], the groups [edge] from the screen's sides) have
/// their icon and their words, from the group's side: its search field and what it finds have them there too.
({double start, double icon, double spacing, double text}) pageRowPlaces(BuildContext context, double edge) {
  final group = sidebarInGroups(context.theme, edge).sidebarStyle.groupStyle, row = group.itemStyle;
  final direction = Directionality.of(context);
  return (
    start: group.padding.resolve(direction).left + row.padding.resolve(direction).left,
    icon: row.iconStyle.base.size!,
    spacing: row.iconSpacing,
    text: row.textStyle.base.fontSize!,
  );
}

/// What is found, its icons and words under the field's own, the page's rows' too.
FItemGroupStyle pageRowsStyle(BuildContext context, double edge) {
  final style = popoverGroupStyle(context), at = pageRowPlaces(context, edge);
  final item = style.itemStyles.base, direction = Directionality.of(context);
  final start = at.start - item.padding.resolve(direction).left;
  EdgeInsets from(EdgeInsetsGeometry padding) => padding.resolve(direction).copyWith(left: start);
  return style.copyWith(
    itemStyles: .delta([
      .all(
        .delta(
          contentStyle: .delta(
            prefixIconStyle: .delta([.all(.delta(size: at.icon))]),
            prefixIconSpacing: at.spacing,
            suffixedPadding: .value(from(item.contentStyle.suffixedPadding)),
            unsuffixedPadding: .value(from(item.contentStyle.unsuffixedPadding)),
          ),
        ),
      ),
    ]),
  );
}
