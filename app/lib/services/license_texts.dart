import 'package:flutter/foundation.dart' show LicenseEntry, LicenseEntryWithLineBreaks, LicenseParagraph;

import 'build_packages.g.dart';

/// The license of something the app has inside that isn't a package (`bootstrap/licenses.dart`).
class BundledLicense extends LicenseEntryWithLineBreaks {
  BundledLicense(String name, String text, {required this.isFont}) : super([name], text);

  final bool isFont;
}

/// A license text and everyone who uses it, with each name's copyright lines. The texts only one
/// name uses are together, one after the other.
typedef LicenseText = ({Map<String, Set<String>> owners, List<LicenseParagraph> paragraphs});

/// Whose [entry] is, without what only builds and tests the app: Flutter registers every package of
/// the project, also those that aren't inside it (internal 1919).
Iterable<String> licenseOwners(LicenseEntry entry) =>
    entry.packages.where((name) => !buildPackages.contains(name));

/// [entries] with each text once, by the first name that uses it. Flutter registers a text again
/// for every package and copyright line. No line is lost.
Future<List<LicenseText>> licenseTexts(Iterable<LicenseEntry> entries) async {
  final texts = <String, LicenseText>{};
  for (final (i, entry) in entries.indexed) {
    if (i % 50 == 49) await Future<void>.delayed(Duration.zero); // a frame may pass in between
    final lines = <String>{};
    final paragraphs = <LicenseParagraph>[];
    for (final paragraph in entry.paragraphs) {
      final text = paragraph.text.trim();
      if (text.isEmpty) continue;
      // Only at the top, maybe under a title: further down such a line belongs to the text.
      if (paragraphs.length < 2 && _copyright.hasMatch(text)) {
        lines.add(text);
      } else {
        paragraphs.add(paragraph);
      }
    }
    final name = (licenseOwners(entry).toList()..sort(_byName)).join(', ');
    // Nothing but copyright paragraphs: they hold this name's own text.
    final key = paragraphs.isEmpty
        ? 'only $name'
        : paragraphs.map((p) => p.text.replaceAll(_blanks, ' ').trim()).join('\n');
    final owners = (texts[key] ??= (owners: {}, paragraphs: paragraphs)).owners;
    (owners[name] ??= {}).addAll(lines);
  }
  final sections = <LicenseText>[];
  final alone = <String, LicenseText>{};
  for (final text in texts.values) {
    if (text.owners.length > 1) {
      sections.add(text);
      continue;
    }
    final MapEntry(key: name, value: lines) = text.owners.entries.single;
    final own = alone[name] ??= (owners: {name: {}}, paragraphs: []);
    own.owners[name]!.addAll(lines);
    own.paragraphs.addAll(text.paragraphs);
  }
  return [
    for (final (:owners, :paragraphs) in sections.followedBy(alone.values))
      (
        owners: {for (final name in owners.keys.toList()..sort(_byName)) name: owners[name]!},
        paragraphs: paragraphs,
      ),
  ]..sort((a, b) => _byName(a.owners.keys.first, b.owners.keys.first));
}

int _byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

final _copyright = RegExp(r'^\W*(copyright\b|\(c\)|©).*\d{4}', caseSensitive: false);
final _blanks = RegExp(r'\s+');
