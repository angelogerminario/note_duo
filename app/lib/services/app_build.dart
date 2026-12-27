/// The build's version and stamp, passed by `scripts/lib.sh` (`--dart-define`); both empty for
/// `flutter run` and tests.
library;

/// UTC compile time, `yyyyMMddHHmm`: the build number (`CFBundleVersion`).
const String buildStamp = String.fromEnvironment('BUILD_STAMP');

/// The version name from `app/pubspec.yaml` (`0.1.0`).
const String appVersion = String.fromEnvironment('APP_VERSION');

/// Whether this build is for the App Store or TestFlight (`scripts/testflight.sh`).
const bool storeBuild = bool.fromEnvironment('APP_STORE');

/// The iOS app's name as Files shows its folder (`ios/Runner/Info.plist`'s display name).
const String iosAppName = String.fromEnvironment('IOS_APP_NAME', defaultValue: 'Note Duo');

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// When [stamp] (UTC `yyyyMMddHHmm`) was built; null when it isn't such a stamp.
DateTime? buildTime(String stamp) {
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})$').firstMatch(stamp);
  if (m == null) return null;
  final [year, month, day, hour, minute] = [for (var i = 1; i <= 5; i++) int.parse(m[i]!)];
  final time = DateTime.utc(year, month, day, hour, minute);
  // DateTime.utc rolls over (month 13 is next January): such a stamp isn't a time.
  return time.month == month && time.day == day && hour < 24 && minute < 60 ? time : null;
}

/// Settings › About › Version: `0.1.0 · 23 Nov 2026, 15:05` (the build time, local);
/// "Development build" without a stamp, `0.1.0 (stamp)` when the stamp isn't a time.
String describeBuild({String version = appVersion, String stamp = buildStamp}) {
  final named = version.isEmpty ? '' : '$version · ';
  if (stamp.isEmpty) return '${named}Development build';
  final time = buildTime(stamp)?.toLocal();
  if (time == null) return version.isEmpty ? 'Build $stamp' : '$version ($stamp)';
  String two(int n) => n.toString().padLeft(2, '0');
  return '$named${time.day} ${_months[time.month - 1]} ${time.year}, ${two(time.hour)}:${two(time.minute)}';
}
