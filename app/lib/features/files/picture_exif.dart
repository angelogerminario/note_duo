import 'dart:isolate';
import 'dart:typed_data';

import 'package:exif/exif.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart' show abbreviatedDate, clockTime;
import 'exif_words.dart';
import 'picture_bytes.dart';

/// A name and its value, both as shown.
typedef ExifRow = ({String name, String value});

/// Rows under a heading.
typedef ExifGroup = ({String title, List<ExifRow> rows});

/// What a picture's file says about how it was taken: a few rows for its Info, and all of them. Only what
/// the file has is in the lists.
class PictureExif {
  const PictureExif({this.taken, this.place, this.camera = const [], this.groups = const []});

  /// "12 Jun 2026, 18:42".
  final String? taken;

  /// Where, in degrees: north and east of 0 are positive.
  final ({double latitude, double longitude})? place;

  /// Camera, Lens, Exposure, Aperture, ISO.
  final List<ExifRow> camera;

  /// Everything the file says, in groups.
  final List<ExifGroup> groups;

  bool get isEmpty => groups.isEmpty;
}

/// The EXIF data of the picture at a path; empty when its file has none, or it can't be read.
final pictureExifProvider = FutureProvider.autoDispose.family<PictureExif, VaultPath>((ref, path) async {
  if (path.kind == VaultItemKind.drawing) return const PictureExif();
  final bytes = await ref.watch(pictureBytesProvider(path).future);
  // A small file takes less time than starting an isolate.
  final use24Hour = WidgetsBinding.instance.platformDispatcher.alwaysUse24HourFormat;
  return bytes.length < 64 * 1024
      ? readPictureExif(bytes, use24Hour: use24Hour)
      : _readInIsolate(bytes, use24Hour);
}, retry: (_, _) => null);

Future<PictureExif> _readInIsolate(Uint8List bytes, bool use24Hour) =>
    Isolate.run(() => readPictureExif(bytes, use24Hour: use24Hour));

/// Reads the EXIF data in a picture's [bytes], its times on a 24-hour clock or a 12-hour one.
Future<PictureExif> readPictureExif(Uint8List bytes, {bool use24Hour = true}) async {
  try {
    return exifOf(await readExifFromBytes(bytes), use24Hour: use24Hour);
  } on Object {
    // The reader throws all sorts at a broken file.
    return const PictureExif();
  }
}

/// [tags] as [PictureExif] shows them.
PictureExif exifOf(Map<String, IfdTag> tags, {bool use24Hour = true}) {
  final read = _Tags(tags);
  final digitized = read.date('EXIF DateTimeDigitized');
  final original = read.date('EXIF DateTimeOriginal') ?? digitized;
  final zone = read.text('EXIF OffsetTime'), zoneTaken = read.text('EXIF OffsetTimeOriginal');
  final across = read.number('Image XResolution') ?? read.number('Image YResolution');
  final make = read.text('Image Make'), model = read.text('Image Model');
  final lens = read.text('EXIF LensModel');
  final focal = lengthText(read.number('EXIF FocalLength'));
  final equal = lengthText(read.number('EXIF FocalLengthIn35mmFilm'));
  final exposure = exposureText(read.number('EXIF ExposureTime'));
  final aperture = apertureText(read.number('EXIF FNumber'));
  final iso = read.number('EXIF ISOSpeedRatings')?.round().toString();
  final latitude = read.degrees('GPS GPSLatitude', 'S'), longitude = read.degrees('GPS GPSLongitude', 'W');
  final placed = latitude != null && longitude != null && latitude.abs() <= 90 && longitude.abs() <= 180;
  final groups = [
    _group('Date', {
      'Taken': dateAndTime(original, seconds: true, use24Hour: use24Hour),
      'Time zone': zoneTaken ?? zone,
      'Edited': dateAndTime(read.date('Image DateTime'), seconds: true, use24Hour: use24Hour),
    }),
    _group('Camera', {
      'Make': make,
      'Model': model,
      'Software': read.text('Image Software'),
      'Lens': lens,
      'Focal length': focal,
      '35 mm equal': equal,
    }),
    _group('Exposure', {
      'Time': exposure,
      'Aperture': aperture,
      'ISO': iso,
      'Bias': biasText(read.number('EXIF ExposureBiasValue')),
      'Program': programs[read.code('EXIF ExposureProgram')],
      'Metering': meterings[read.code('EXIF MeteringMode')],
      'White balance': whiteBalances[read.code('EXIF WhiteBalance')],
      'Flash': flashText(read.code('EXIF Flash')),
    }),
    _group('Location', {
      if (placed) ...{
        'Latitude': degreesText(latitude, 'N', 'S'),
        'Longitude': degreesText(longitude, 'E', 'W'),
      },
      'Altitude': altitudeText(read.number('GPS GPSAltitude'), below: read.code('GPS GPSAltitudeRef') == 1),
      'Direction': switch (read.number('GPS GPSImgDirection')) {
        final way? => '${way.round()}°',
        null => null,
      },
    }),
    _group('Picture', {
      'Orientation': orientations[read.code('Image Orientation')],
      'Color space': colorSpaces[read.code('EXIF ColorSpace')],
      'Resolution': resolutionText(across, centimetres: read.code('Image ResolutionUnit') == 3),
    }),
    (title: 'Other', rows: read.rest()),
  ].where((group) => group.rows.isNotEmpty).toList();
  return PictureExif(
    taken: dateAndTime(original, use24Hour: use24Hour),
    place: placed ? (latitude: latitude, longitude: longitude) : null,
    camera: _rows({
      'Camera': cameraName(make, model),
      'Lens': [?shortLens(lens, model), ?(equal ?? focal)?.replaceAll(' ', '\u00A0')].join(', '),
      'Exposure': exposure,
      'Aperture': aperture,
      'ISO': iso,
    }),
    groups: groups,
  );
}

ExifGroup _group(String title, Map<String, String?> values) => (title: title, rows: _rows(values));

List<ExifRow> _rows(Map<String, String?> values) => [
  for (final MapEntry(:key, :value) in values.entries)
    if (value != null && value.isNotEmpty) (name: key, value: value),
];

/// "12 Jun 2026, 18:42", with its [seconds] too when asked.
String? dateAndTime(DateTime? time, {bool seconds = false, bool use24Hour = true}) {
  if (time == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  var clock = clockTime(time, use24Hour: use24Hour);
  if (seconds) {
    clock = clock.replaceFirstMapped(RegExp(r'\d\d(?!.*\d)'), (Match m) => '${m[0]}:${two(time.second)}');
  }
  return '${abbreviatedDate(time)}, $clock';
}

/// A file's tags, each kept as read once one of these has given it.
class _Tags {
  _Tags(this._tags);

  final Map<String, IfdTag> _tags;
  final _read = <String>{};

  IfdTag? _take(String name) {
    _read.add(name);
    return _tags[name];
  }

  String? text(String name) {
    final text = _clean(_take(name)?.printable ?? '');
    return text.isEmpty ? null : text;
  }

  /// The first number of [name].
  double? number(String name) => _numbers(_take(name)).firstOrNull;

  int? code(String name) => number(name)?.round();

  /// Degrees, minutes and seconds as one number, negative on the [negative] side.
  double? degrees(String name, String negative) {
    final parts = _numbers(_take(name)), side = text('${name}Ref');
    if (parts.isEmpty) return null;
    var degrees = 0.0, part = 1;
    for (final n in parts.take(3)) {
      degrees += n / part;
      part *= 60;
    }
    return side == negative ? -degrees : degrees;
  }

  /// "2026:06:12 18:42:07", by the camera's clock.
  DateTime? date(String name) {
    final m = RegExp(r'^(\d{4})\D(\d\d)\D(\d\d)\D(\d\d)\D(\d\d)(?:\D(\d\d))?').firstMatch(text(name) ?? '');
    if (m == null) return null;
    final [year, month, day, hour, minute, second] = [for (var i = 1; i <= 6; i++) int.parse(m[i] ?? '0')];
    if (year == 0 || month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(year, month, day, hour, minute, second);
  }

  /// What nothing has asked for, by the tags' own names. Without the small picture inside, the camera
  /// maker's private data, places in the file, and long lists of numbers.
  List<ExifRow> rest() => [
    for (final MapEntry(:key, :value) in _tags.entries)
      if (!_read.contains(key) && !_inner.hasMatch(key))
        if (_clean(value.printable) case final text when text.isNotEmpty && !_isLongList(text))
          (name: tagName(key), value: text.length > 200 ? '${text.substring(0, 200)}…' : text),
  ];

  static final _inner = RegExp(
    '^(Thumbnail|MakerNote|JPEGThumbnail|TIFFThumbnail)|Tag 0x|Offset\$|MakerNote|GPSInfo|ApplicationNotes|Padding',
  );

  static bool _isLongList(String text) => text.startsWith('[') && ','.allMatches(text).length > 8;

  /// Without the zeros that end a text in a file, and what can't be shown.
  static String _clean(String text) => text.replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ').trim();

  static List<double> _numbers(IfdTag? tag) => [
    for (final n in tag?.values.toList() ?? const <Object?>[])
      if (n is Ratio)
        if (n.denominator != 0) n.numerator / n.denominator else ...const <double>[]
      else if (n is int)
        n.toDouble(),
  ];
}
