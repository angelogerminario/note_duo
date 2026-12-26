import 'dart:math' as math;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// The focus of a search field that is part of a page or a sidebar. Once lost it is taken again only
/// after a touch ([wake]): when the page that took it goes away (another note, a menu), Flutter
/// gives it back to the field the scope had before, which brought the keyboard back.
class RestingFocusNode extends FocusNode {
  RestingFocusNode({super.debugLabel}) {
    addListener(_changed);
  }

  bool _focused = false;

  void _changed() {
    // Only when it is lost: changing canRequestFocus tells the listeners too.
    if (_focused && !hasFocus) canRequestFocus = false;
    _focused = hasFocus;
  }

  /// A touch, a click: it may be focused again.
  void wake() => canRequestFocus = true;
}

/// The app's search field, one element wherever something is searched (the sidebar's notes, the
/// calendar's events, the command palette, find in page, icons, repositories): forui's text field
/// with a search icon at its start and, while it has text, its clear button ([clearable]). forui
/// has no search field of its own.
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    this.control = const .managed(),
    this.focusNode,
    this.hint = 'Search',
    this.size = .md,
    this.autofocus = false,
    this.autocorrect = true,
    this.clearable = true,
    this.bare = false,
    this.inRows = false,
    this.fontSize,
    this.suffix,
    this.textInputAction = TextInputAction.search,
    this.onSubmit,
    this.onEditingComplete,
    this.onTapOutside,
  });

  final FTextFieldControl control;
  final FocusNode? focusNode;
  final String hint;
  final FTextFieldSizeVariant size;
  final bool autofocus;
  final bool autocorrect;

  /// Whether a clear button shows while it has text.
  final bool clearable;

  /// Only its words, no box and no icon: in a bar that is its box (a phone's find).
  final bool bare;

  /// Over a sidebar's rows, as wide as they are: its icon and words stand under one another with theirs.
  final bool inRows;

  /// Its words' size when [bare]; null: the text field's own.
  final double? fontSize;

  /// What stands at its end (how many were found).
  final Widget? suffix;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmit;
  final VoidCallback? onEditingComplete;
  final TapRegionCallback? onTapOutside;

  @override
  Widget build(BuildContext context) => FTextField(
    control: control,
    focusNode: focusNode,
    hint: hint,
    size: size,
    style: bare
        ? .delta(
            color: .delta([.all(const Color(0x00000000))]),
            contentTextStyle: fontSize == null ? null : .delta([.all(.delta(fontSize: fontSize))]),
            hintTextStyle: fontSize == null ? null : .delta([.all(.delta(fontSize: fontSize))]),
            border: .delta([
              .all(context.theme.textFieldStyles.md.border.base.copyWith(borderSide: BorderSide.none)),
            ]),
            constraints: fontSize == null ? null : const BoxConstraints(),
            // As high as the box's own, so its words stand in the middle of it.
            contentPadding: .value(
              EdgeInsets.symmetric(
                // Words of a size of their own: the bar round it says how high it is.
                vertical: fontSize != null
                    ? 0
                    : context.theme.textFieldStyles.md.contentPadding.resolve(Directionality.of(context)).top,
              ),
            ),
          )
        : const .context(),
    autofocus: autofocus,
    autocorrect: autocorrect,
    textInputAction: textInputAction,
    onSubmit: onSubmit,
    onEditingComplete: onEditingComplete,
    onTapOutside: onTapOutside,
    suffixBuilder: suffix == null ? null : (_, _, _) => suffix!,
    prefixBuilder: bare ? null : (context, style, variants) => _icon(context, style),
    clearable: clearable ? (value) => value.text.isNotEmpty : FTextField.defaultClearable,
  );

  Widget _icon(BuildContext context, FTextFieldStyle style) {
    final color = context.theme.colors.mutedForeground;
    if (!inRows) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: Icon(FLucideIcons.search, size: 16, color: color),
      );
    }
    final row = context.theme.sidebarStyle.groupStyle.itemStyle, direction = Directionality.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: row.padding.resolve(direction).left,
        end: iconGap(row.iconSpacing),
      ),
      child: Icon(FLucideIcons.search, size: row.iconStyle.base.size, color: color),
    );
  }

  /// What the text field puts between its icon and its words.
  static const _wordsGap = 4.0;

  /// The room after an icon before the field for its words to stand [spacing] from it.
  static double iconGap(double spacing) => math.max(0, spacing - _wordsGap);
}
