import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/services.dart' show AssetBundle;

import '../services/license_texts.dart';

/// The app's own license and the notices of what it has inside that isn't a package: each one's name and its file in `assets/`.
/// Pub's packages register their own.
const bundledLicenses = <String, String>{
  'Note Duo': 'licenses/note_duo.txt',
  'holidays': 'holidays.LICENSE',
  'Mermaid': 'licenses/mermaid.txt',
  'PDFium': 'licenses/pdfium.txt',
  'Sparkle': 'licenses/sparkle.txt',
  'WebView2, WIL and C++/WinRT': 'licenses/windows_libraries.txt',
  'BIP 39 word list': 'licenses/bip39.txt',
  'HTML entities': 'licenses/html_entities.txt',
  'CodeMirror': 'licenses/codemirror.txt',
  'highlight.js': 'licenses/highlight_js.txt',
  'KaTeX fonts': 'licenses/katex_fonts.txt',
  'Octicons': 'licenses/octicons.txt',
  'DM Sans': 'fonts/dm_sans/OFL.txt',
  'Fira Code': 'fonts/fira_code/OFL.txt',
  'Geist Mono': 'fonts/geist_mono/OFL.txt',
  'IBM Plex Mono': 'fonts/ibm_plex_mono/OFL.txt',
  'JetBrains Mono': 'fonts/jetbrains_mono/OFL.txt',
  'Libre Baskerville': 'fonts/libre_baskerville/OFL.txt',
  'Lora': 'fonts/lora/OFL.txt',
  'Merriweather': 'fonts/merriweather/OFL.txt',
  'Outfit': 'fonts/outfit/OFL.txt',
  'Source Serif 4': 'fonts/source_serif_4/OFL.txt',
};

/// Adds [bundledLicenses] to Flutter's list. They are read when Settings › Licenses asks.
void registerBundledLicenses(AssetBundle bundle) =>
    LicenseRegistry.addLicense(() => readBundledLicenses(bundle));

Stream<BundledLicense> readBundledLicenses(AssetBundle bundle) async* {
  for (final MapEntry(key: name, value: file) in bundledLicenses.entries) {
    yield BundledLicense(
      name,
      await bundle.loadString('assets/$file'),
      isFont: file.startsWith('fonts/') || file == 'licenses/katex_fonts.txt',
    );
  }
}
