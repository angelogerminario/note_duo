import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/brand_marks.dart';

void main() {
  testWidgets('GitHub’s mark takes an icon’s place: its size and colour', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: IconTheme(
            data: IconThemeData(size: 20, color: Color(0xFF123456)),
            child: GitHubMark(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(GitHubMark)), const Size(20, 20));
    final picture = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(picture.colorFilter, const ColorFilter.mode(Color(0xFF123456), BlendMode.srcIn));
    expect(tester.takeException(), isNull);
  });
}
