#if os(iOS)
import Flutter
import UIKit
#else
import AppKit
import FlutterMacOS
#endif
import EventKit
import Foundation

/// The `calendars` channel (app/lib/platform/device_calendars.dart; internal 1111–1114): the
/// calendars of this iPhone, iPad or Mac through EventKit, the accounts set up in the system's
/// settings (iCloud, Google, Exchange, on the device), read on a queue of their own. The same
/// file on iOS and macOS.
///
/// `noteduo/calendars`:
/// - `access` → "granted", "notAsked", "denied", "restricted" or "writeOnly"
/// - `requestAccess` → the same, after the system asks (it asks once; then Settings)
/// - `openSettings` → the app's page in Settings (iOS), Privacy › Calendars (macOS)
/// - `calendars` → [{id, name, color "#RRGGBB", account, accountId, accountKind, writable}]
/// - `events` {from, to: ms since 1970} → each time of an event in that span (a repeating
///   one's each time): [{id, calendar, occurrence, start, end (ms), allDay, title, location?,
///   notes?, url?, reminder? (minutes before), repeat? ("daily", "weekdays", "weekly",
///   "biweekly", "monthly", "yearly", "custom"), until? (ms), detached}]; cancelled ones left out
/// - `save` {calendar, id?, occurrence?, following, title, start, end, allDay, location?, notes?,
///   url?, reminder? (only when it changed: null removes it), repeat?, until?} → the event's id:
///   a new event (no id), or an event's time at `occurrence` alone or with the ones after it
///   (`following`); `repeat` makes it repeat (an event that doesn't yet)
/// - `remove` {id, occurrence, following}: its time at `occurrence`, or with the ones after it
/// - to Dart: `changed` when the calendars change (another app, an account's sync)
enum DeviceCalendars {
  private static var store = EKEventStore()
  private static let queue = DispatchQueue(label: "noteduo.calendars", qos: .userInitiated)
  private static var channel: FlutterMethodChannel?
  private static var observer: NSObjectProtocol?

  static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
    let messenger = registrar.messenger()
    #else
    let messenger = registrar.messenger
    #endif
    let channel = FlutterMethodChannel(name: "noteduo/calendars", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "access":
        result(accessName())
      case "requestAccess":
        guard EKEventStore.authorizationStatus(for: .event) == .notDetermined else {
          return result(accessName())
        }
        store.requestFullAccessToEvents { _, _ in
          DispatchQueue.main.async {
            // A store made before access was given lists no calendars: a new one.
            if granted { queue.sync { store = EKEventStore() } }
            observe()
            result(accessName())
          }
        }
      case "openSettings":
        openSettings()
        result(nil)
      case "calendars":
        guard granted else { return result([[String: Any]]()) }
        queue.async {
          let list = store.calendars(for: .event).map(calendarMap)
          DispatchQueue.main.async { result(list) }
        }
      case "events":
        guard let args = call.arguments as? [String: Any],
              let from = args["from"] as? NSNumber, let to = args["to"] as? NSNumber
        else { return result(FlutterError(code: "args", message: "from and to", details: nil)) }
        guard granted else { return result([[String: Any]]()) }
        queue.async {
          let predicate = store.predicateForEvents(
            withStart: date(from), end: date(to), calendars: nil)
          let list = store.events(matching: predicate)
            .filter { $0.status != .canceled }
            .map(eventMap)
          DispatchQueue.main.async { result(list) }
        }
      case "save", "remove":
        guard granted, let args = call.arguments as? [String: Any] else {
          return result(FlutterError(code: "access", message: "No access to the calendars.", details: nil))
        }
        queue.async {
          do {
            let id = try call.method == "save" ? save(args) : remove(args)
            DispatchQueue.main.async { result(id) }
          } catch {
            let message = (error as? Failure)?.message ?? error.localizedDescription
            DispatchQueue.main.async { result(FlutterError(code: "failed", message: message, details: nil)) }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    if granted { observe() }
  }

  private static var granted: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

  private static func accessName() -> String {
    switch EKEventStore.authorizationStatus(for: .event) {
    case .fullAccess: return "granted"
    case .writeOnly: return "writeOnly"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notAsked"
    @unknown default: return "denied"
    }
  }

  /// `changed` to Dart whenever the calendars change, after access is given.
  private static func observe() {
    guard observer == nil, granted else { return }
    observer = NotificationCenter.default.addObserver(
      forName: .EKEventStoreChanged, object: nil, queue: .main
    ) { _ in
      channel?.invokeMethod("changed", arguments: nil)
    }
  }

  private static func openSettings() {
    #if os(iOS)
    if let url = URL(string: UIApplication.openSettingsURLString) {
      UIApplication.shared.open(url)
    }
    #else
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
      NSWorkspace.shared.open(url)
    }
    #endif
  }

  private static func date(_ ms: NSNumber) -> Date { Date(timeIntervalSince1970: ms.doubleValue / 1000) }

  private static func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }

  private struct Failure: Error { let message: String }

  /// The event's time at [occurrence] (a repeating event's), else the event.
  private static func find(_ id: String, _ occurrence: NSNumber?) -> EKEvent? {
    guard let first = store.event(withIdentifier: id) else { return nil }
    guard let occurrence, first.hasRecurrenceRules else { return first }
    let at = date(occurrence)
    // A time moved on its own keeps the time it had in its series: near it first, then wider.
    for days in [2.0, 400.0] {
      let predicate = store.predicateForEvents(
        withStart: at.addingTimeInterval(-days * 86400), end: at.addingTimeInterval(days * 86400),
        calendars: [first.calendar])
      if let found = store.events(matching: predicate).first(where: {
        $0.eventIdentifier == id && abs(($0.occurrenceDate ?? $0.startDate).timeIntervalSince(at)) < 1
      }) {
        return found
      }
    }
    return nil
  }

  private static func save(_ a: [String: Any]) throws -> String? {
    guard let calendarId = a["calendar"] as? String, let calendar = store.calendar(withIdentifier: calendarId),
          let start = a["start"] as? NSNumber, let end = a["end"] as? NSNumber
    else { throw Failure(message: "That calendar isn’t on this device any more.") }
    let event: EKEvent
    if let id = a["id"] as? String {
      guard let found = find(id, a["occurrence"] as? NSNumber) else {
        throw Failure(message: "The event is gone: it was deleted on another device or app.")
      }
      event = found
    } else {
      event = EKEvent(eventStore: store)
    }
    event.calendar = calendar
    event.title = a["title"] as? String ?? ""
    event.isAllDay = a["allDay"] as? Bool ?? false
    event.startDate = date(start)
    event.endDate = date(end)
    event.location = a["location"] as? String
    event.notes = a["notes"] as? String
    event.url = (a["url"] as? String).flatMap { URL(string: $0) }
    if a.keys.contains("reminder") {
      event.alarms = (a["reminder"] as? NSNumber).map { [EKAlarm(relativeOffset: -$0.doubleValue * 60)] }
    }
    if let name = a["repeat"] as? String, !event.hasRecurrenceRules,
       let rule = rule(name, until: (a["until"] as? NSNumber).map(date)) {
      event.recurrenceRules = [rule]
    }
    try store.save(event, span: a["following"] as? Bool == true ? .futureEvents : .thisEvent, commit: true)
    return event.eventIdentifier
  }

  private static func remove(_ a: [String: Any]) throws -> String? {
    guard let id = a["id"] as? String, let event = find(id, a["occurrence"] as? NSNumber) else {
      throw Failure(message: "The event is gone: it was deleted on another device or app.")
    }
    try store.remove(event, span: a["following"] as? Bool == true ? .futureEvents : .thisEvent, commit: true)
    return nil
  }

  /// The editor's repeat (planner's `Repeat`) as EventKit's rule, until [until] (its last time).
  private static func rule(_ name: String, until: Date?) -> EKRecurrenceRule? {
    let end = until.map { EKRecurrenceEnd(end: $0) }
    let weekdays = [EKWeekday.monday, .tuesday, .wednesday, .thursday, .friday].map { EKRecurrenceDayOfWeek($0) }
    switch name {
    case "daily": return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: end)
    case "weekdays":
      return EKRecurrenceRule(
        recurrenceWith: .weekly, interval: 1, daysOfTheWeek: weekdays, daysOfTheMonth: nil,
        monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: end)
    case "weekly": return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: end)
    case "biweekly": return EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: end)
    case "monthly": return EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: end)
    case "yearly": return EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: end)
    default: return nil
    }
  }

  /// An event's rule as the editor's repeat; "custom" for another.
  private static func repeatName(_ rule: EKRecurrenceRule) -> String {
    let days = Set((rule.daysOfTheWeek ?? []).map { $0.dayOfTheWeek.rawValue })
    let plain = (rule.daysOfTheMonth ?? []).isEmpty && (rule.monthsOfTheYear ?? []).isEmpty
      && (rule.setPositions ?? []).isEmpty && rule.recurrenceEnd?.occurrenceCount ?? 0 == 0
    guard plain else { return "custom" }
    switch (rule.frequency, rule.interval) {
    case (.daily, 1) where days.isEmpty: return "daily"
    case (.weekly, 1) where days == [2, 3, 4, 5, 6]: return "weekdays"
    case (.weekly, 1) where days.count <= 1: return "weekly"
    case (.weekly, 2) where days.count <= 1: return "biweekly"
    case (.monthly, 1) where days.isEmpty: return "monthly"
    case (.yearly, 1) where days.isEmpty: return "yearly"
    default: return "custom"
    }
  }

  private static func calendarMap(_ c: EKCalendar) -> [String: Any] {
    let source: EKSource? = c.source
    return [
      "id": c.calendarIdentifier,
      "name": c.title,
      "color": hex(c.cgColor),
      "account": source?.title ?? "",
      "accountId": source?.sourceIdentifier ?? "",
      "accountKind": kindName(source?.sourceType, c.type),
      "writable": c.allowsContentModifications,
    ]
  }

  private static func kindName(_ source: EKSourceType?, _ type: EKCalendarType) -> String {
    if type == .birthday { return "birthdays" }
    switch source {
    case .local: return "local"
    case .exchange: return "exchange"
    case .calDAV: return "caldav"
    case .mobileMe: return "icloud"
    case .subscribed: return "subscribed"
    case .birthdays: return "birthdays"
    default: return "other"
    }
  }

  private static func eventMap(_ e: EKEvent) -> [String: Any] {
    var map: [String: Any] = [
      "id": e.eventIdentifier ?? "",
      "calendar": e.calendar?.calendarIdentifier ?? "",
      "occurrence": ms(e.occurrenceDate ?? e.startDate),
      "start": ms(e.startDate),
      "end": ms(e.endDate),
      "allDay": e.isAllDay,
      "title": e.title ?? "",
      "detached": e.isDetached,
    ]
    if let location = e.location, !location.isEmpty { map["location"] = location }
    if let notes = e.notes, !notes.isEmpty { map["notes"] = notes }
    if let url = e.url?.absoluteString, !url.isEmpty { map["url"] = url }
    if let alarm = e.alarms?.first(where: { $0.absoluteDate == nil }) {
      map["reminder"] = Int((-alarm.relativeOffset / 60).rounded())
    }
    if let rule = e.recurrenceRules?.first {
      map["repeat"] = repeatName(rule)
      if let until = rule.recurrenceEnd?.endDate { map["until"] = ms(until) }
    }
    return map
  }

  /// A calendar's colour in sRGB, `#RRGGBB`.
  private static func hex(_ color: CGColor?) -> String {
    guard let color,
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let rgb = color.converted(to: space, intent: .defaultIntent, options: nil),
          let c = rgb.components, c.count >= 3
    else { return "#1E88E5" }
    func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
    return String(format: "#%02X%02X%02X", byte(c[0]), byte(c[1]), byte(c[2]))
  }
}
