import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// A page's scrolling column, at most a readable width, in the middle: under the title on a phone,
/// and of the page beside the sidebar in a regular window ([beside]). Its offset is kept
/// ([KeptScroll]).
class SettingsPageScroll extends StatelessWidget {
  const SettingsPageScroll({
    super.key,
    required this.id,
    required this.child,
    this.beside = false,
    this.roomy = false,
  });

  /// Keeps each page's scroll offset apart (and the list's, while a page is open).
  final String id;
  final Widget child;
  final bool beside;

  /// A page with pictures in rows: wider beside the sidebar.
  final bool roomy;

  /// The widest a page's column gets, beside the sidebar (times the size scaling) and on its own.
  static const _besideWidth = 560.0, _roomyWidth = 640.0, _width = 680.0;

  static double widthOf(BuildContext context, {required bool beside, bool roomy = false}) =>
      beside ? (roomy ? _roomyWidth : _besideWidth) * context.tokens.scaling : _width;

  static EdgeInsets _paddingOf(BuildContext context, {required bool beside}) {
    final pad = context.tokens.padding, insets = MediaQuery.paddingOf(context);
    return EdgeInsets.fromLTRB(
      pad * (beside ? 2 : 1) + (beside ? 0 : insets.left),
      pad * 1.5,
      pad * (beside ? 2 : 1) + (beside ? insets.right : 0),
      pad * 2 + insets.bottom,
    );
  }

  @override
  Widget build(BuildContext context) => KeptScroll(
    id: id,
    builder: (context, controller) => SingleChildScrollView(
      controller: controller,
      child: Padding(
        padding: _paddingOf(context, beside: beside),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: widthOf(context, beside: beside, roomy: roomy),
            ),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// [SettingsPageScroll] for a long page: only what is in view is built.
class SettingsPageList extends StatelessWidget {
  const SettingsPageList({
    super.key,
    required this.id,
    required this.itemCount,
    required this.itemBuilder,
    this.beside = false,
  });

  final String id;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool beside;

  @override
  Widget build(BuildContext context) => KeptScroll(
    id: id,
    builder: (context, controller) => ListView.builder(
      controller: controller,
      padding: SettingsPageScroll._paddingOf(context, beside: beside),
      itemCount: itemCount,
      itemBuilder: (context, i) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: SettingsPageScroll.widthOf(context, beside: beside)),
          child: SizedBox(width: double.infinity, child: itemBuilder(context, i)),
        ),
      ),
    ),
  );
}
