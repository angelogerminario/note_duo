// Settings › About › Licenses: the app's own and the others' groups, their texts, and back.
import 'package:flutter/foundation.dart' show LicenseParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/settings/licenses_page.dart';
import 'package:note_duo/services/license_texts.dart';

import '../../shell/support.dart';

const _own = <LicenseText>[
  (owners: {'Note Duo': {}}, paragraphs: [LicenseParagraph('Ours', 0)]),
];
const _packages = <LicenseText>[
  (
    owners: {
      'alpha': {'Copyright Al'},
      'beta': {'Copyright Bo'},
    },
    paragraphs: [LicenseParagraph('Do what you want', 0)],
  ),
  (owners: {'zeta': {}}, paragraphs: [LicenseParagraph('Do it too', 1)]),
];

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key).hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size, back) in [
    ('a phone', const Size(400, 800), 'settings-back'),
    ('a regular window', const Size(1200, 800), 'settings-page-back'),
  ]) {
    testWidgets('$name: the app’s own, the others’, and back', (tester) async {
      await pumpNoteDuo(
        tester,
        await hostWith(const {'Ideas.md': '# Ideas'}),
        alphaOpen(),
        size: size,
        overrides: [
          licenseTextsProvider.overrideWith(
            (ref, group) async => group == LicenseGroup.own ? _own : _packages,
          ),
        ],
      );
      await press(tester, LogicalKeyboardKey.comma, meta: true);
      if (size.width > 1000) await _tap(tester, 'settings-nav-about');
      await _tap(tester, 'settings-licenses');

      await _tap(tester, 'licenses-own');
      expect(find.text('Ours'), findsOneWidget);
      expect(find.text('Do what you want'), findsNothing);
      await tester.tap(_key(back).hitTestable());
      await tester.pumpAndSettle();

      await _tap(tester, 'licenses-packages');
      for (final text in [
        'alpha',
        'Copyright Al',
        'beta',
        'Copyright Bo',
        'Do what you want',
        'zeta',
        'Do it too',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.text(LicenseGroup.packages.title).hitTestable(), findsOneWidget, reason: 'the title');
      await tester.tap(_key(back).hitTestable());
      await tester.pumpAndSettle();
      expect(_key('licenses-own').hitTestable(), findsOneWidget);
      await closeApp(tester);
    });
  }
}
