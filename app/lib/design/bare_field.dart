import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// A text field drawn as words on the card it is in: no box of its own. [size]: the words'.
FTextFieldStyleDelta bareField(BuildContext context, {double? size}) => .delta(
  color: .delta([.all(const Color(0x00000000))]),
  border: .delta([
    .all(context.theme.textFieldStyles.md.border.base.copyWith(borderSide: BorderSide.none)),
  ]),
  contentTextStyle: .delta([if (size != null) .all(.delta(fontSize: size))]),
  contentPadding: .value(EdgeInsets.symmetric(vertical: context.tokens.gap)),
);
