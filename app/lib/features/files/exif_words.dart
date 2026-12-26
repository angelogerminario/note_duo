// How a picture's EXIF values read (picture_exif.dart).

/// 1.78, 6.77, 24: at most two decimals, none that are 0.
String shortNumber(double n) {
  final text = n.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// "1/250 s", "0.6 s", "30 s".
String? exposureText(double? seconds) {
  if (seconds == null || seconds <= 0) return null;
  final parts = 1 / seconds;
  final whole = (parts - parts.round()).abs() < 0.05;
  return seconds < 1 && (whole || parts > 4) ? '1/${parts.round()} s' : '${shortNumber(seconds)} s';
}

/// "f/1.78".
String? apertureText(double? number) => number == null || number <= 0 ? null : 'f/${shortNumber(number)}';

/// "24 mm".
String? lengthText(double? millimetres) =>
    millimetres == null || millimetres <= 0 ? null : '${shortNumber(millimetres)} mm';

/// "0 EV", "+0.33 EV", "−1 EV".
String? biasText(double? steps) {
  if (steps == null) return null;
  final size = shortNumber(steps.abs());
  return '${size == '0'
      ? ''
      : steps < 0
      ? '−'
      : '+'}$size EV';
}

/// "38.7223° N".
String degreesText(double degrees, String positive, String negative) =>
    '${degrees.abs().toStringAsFixed(4)}° ${degrees < 0 ? negative : positive}';

/// "38.7223, −9.1393".
String placeText(({double latitude, double longitude}) place) =>
    [place.latitude, place.longitude].map((d) => d.toStringAsFixed(4).replaceFirst('-', '−')).join(', ');

/// "12 m".
String? altitudeText(double? metres, {required bool below}) =>
    metres == null ? null : '${below && metres.round() != 0 ? '−' : ''}${metres.round()} m';

/// "72 dpi".
String? resolutionText(double? dots, {required bool centimetres}) =>
    dots == null || dots <= 0 ? null : '${shortNumber(dots)} ${centimetres ? 'per cm' : 'dpi'}';

/// Whether it went off is the first bit.
String? flashText(int? flash) => switch (flash) {
  null => null,
  final f when f.isOdd => 'On',
  _ => 'Off',
};

/// "iPhone 17 Pro", "NIKON Z 6", "Canon EOS R6": the maker's name first when a model of numbers and
/// letters is all there is.
String? cameraName(String? make, String? model) {
  if (model == null) return make;
  if (make == null || make == 'Apple') return model;
  final first = make.split(' ').first;
  return model.toLowerCase().contains(first.toLowerCase()) ? model : '$first $model';
}

/// A phone's lens without the phone's name and the numbers that have rows of their own: "iPhone 17 Pro
/// back triple camera 6.765mm f/1.78" is "Back triple camera".
String? shortLens(String? lens, String? model) {
  if (lens == null || model == null || !lens.startsWith(model)) return lens;
  final rest = lens.substring(model.length).replaceFirst(RegExp(r'\s*[\d.]+\s*mm.*$'), '').trim();
  return rest.isEmpty ? null : '${rest[0].toUpperCase()}${rest.substring(1)}';
}

/// "EXIF SceneCaptureType" is "Scene capture type".
String tagName(String key) {
  final name = key.substring(key.indexOf(' ') + 1);
  final words = name
      .replaceAllMapped(RegExp('([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .replaceAllMapped(RegExp('([A-Z])([A-Z][a-z])'), (m) => '${m[1]} ${m[2]}')
      .split(' ');
  return [
    for (final (i, w) in words.indexed)
      i == 0 || w == w.toUpperCase() ? w : '${w[0].toLowerCase()}${w.substring(1)}',
  ].join(' ');
}

const programs = {
  1: 'Manual',
  2: 'Automatic',
  3: 'Aperture priority',
  4: 'Shutter priority',
  5: 'Creative',
  6: 'Action',
  7: 'Portrait',
  8: 'Landscape',
};

const meterings = {
  1: 'Average',
  2: 'Center-weighted',
  3: 'Spot',
  4: 'Several spots',
  5: 'Whole picture',
  6: 'Part of the picture',
};

const whiteBalances = {0: 'Automatic', 1: 'Manual'};

const orientations = {
  1: 'Upright',
  2: 'Mirrored',
  3: 'Upside down',
  4: 'Upside down, mirrored',
  5: 'Turned left, mirrored',
  6: 'Turned right',
  7: 'Turned right, mirrored',
  8: 'Turned left',
};

const colorSpaces = {1: 'sRGB', 2: 'Adobe RGB', 0xffff: 'Not sRGB'};
