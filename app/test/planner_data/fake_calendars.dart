import 'package:note_duo/platform/device_calendars.dart';

/// The device's calendars with no events: how often it was asked for them ([asked]); it answers [says].
final class FakeCalendars implements DeviceCalendars {
  FakeCalendars({this.status = CalendarAccess.notAsked, this.says = CalendarAccess.granted});

  CalendarAccess status, says;
  int asked = 0;

  @override
  bool get available => true;

  @override
  Future<CalendarAccess> access() async => status;

  @override
  Future<CalendarAccess> requestAccess() async {
    asked++;
    return status = says;
  }

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<DeviceCalendar>> calendars() async => const [];

  @override
  Future<List<DeviceEvent>> events(DateTime from, DateTime to) async => const [];

  @override
  Stream<void> get changes => const Stream.empty();

  @override
  Future<String?> save(DeviceEventEdit e) async => null;

  @override
  Future<void> remove(String id, DateTime occurrence, {required bool following}) async {}
}
