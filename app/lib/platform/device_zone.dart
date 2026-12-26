import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

/// The device's time zone by its IANA name (`Europe/Rome`), which Dart's `DateTime` doesn't
/// give (only `CET`): a new CalDAV event's times are written in it (internal 1130). Null when
/// the system doesn't say; tests give their own.
abstract interface class DeviceZone {
  Future<String?> name();
}

final deviceZoneProvider = Provider<DeviceZone>((ref) => const SystemZone());

/// The system's zone (`flutter_timezone`: the platform's own call on all five systems).
final class SystemZone implements DeviceZone {
  const SystemZone();

  @override
  Future<String?> name() async {
    try {
      final id = (await FlutterTimezone.getLocalTimezone()).identifier;
      return id.contains('/') || id == 'UTC' ? id : null;
    } on Object {
      return null;
    }
  }
}

/// A zone given (tests, or none).
final class FixedZone implements DeviceZone {
  const FixedZone(this.zone);
  final String? zone;

  @override
  Future<String?> name() async => zone;
}
