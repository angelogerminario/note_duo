// License texts shown once each, with everyone who uses them.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/license_texts.dart';

void main() {
  test('the same text is there once, with every name and copyright line', () async {
    final texts = await licenseTexts([
      const LicenseEntryWithLineBreaks(['zeta'], 'Copyright 2020 Zed\n\nDo what\nyou want.\n\nNo warranty.'),
      const LicenseEntryWithLineBreaks(['Beta'], 'Another text.'),
      const LicenseEntryWithLineBreaks(['alpha'], '(c) 2021 Al\n\nDo what you want.\n\nNo warranty.'),
      const LicenseEntryWithLineBreaks(['alpha'], 'Copyright 2022 Ann\n\nDo what you want.\n\nNo warranty.'),
    ]);
    expect(texts.length, 2);
    expect(texts.first.owners.keys, ['alpha', 'zeta']);
    expect(texts.first.owners['alpha'], {'(c) 2021 Al', 'Copyright 2022 Ann'});
    expect(texts.first.owners['zeta'], {'Copyright 2020 Zed'});
    expect(texts.first.paragraphs.map((p) => p.text), ['Do what you want.', 'No warranty.']);
    expect(texts.last.owners.keys, ['Beta']);
  });

  test("a name's own texts are together, a text that is one paragraph too", () async {
    final texts = await licenseTexts([
      const LicenseEntryWithLineBreaks(['alpha'], 'First.'),
      const LicenseEntryWithLineBreaks(['beta'], 'Copyright 2020 Bo. Do what you want.'),
      const LicenseEntryWithLineBreaks(['alpha'], 'Copyright 2021 Al. Keep this.'),
      const LicenseEntryWithLineBreaks(['alpha'], 'Second.'),
    ]);
    expect(texts.map((t) => t.owners.keys.single), ['alpha', 'beta']);
    expect(texts.first.owners['alpha'], {'Copyright 2021 Al. Keep this.'});
    expect(texts.first.paragraphs.map((p) => p.text), ['First.', 'Second.']);
    expect(texts.last.owners['beta'], {'Copyright 2020 Bo. Do what you want.'});
  });

  test('a line like a copyright further down stays in the text', () async {
    const text =
        'A title.\n\nCopyright 2020 Al\n\nYou may copy it.\n\n(c) You must keep this.\n\nCopyright 1999 Bo';
    final [license] = await licenseTexts([
      const LicenseEntryWithLineBreaks(['alpha'], text),
    ]);
    expect(license.owners['alpha'], {'Copyright 2020 Al'});
    expect(license.paragraphs.map((p) => p.text), [
      'A title.',
      'You may copy it.',
      '(c) You must keep this.',
      'Copyright 1999 Bo',
    ]);
  });
}
