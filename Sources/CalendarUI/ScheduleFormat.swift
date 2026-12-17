// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

/// A shared date and clock policy for SwiftUI labels and the AppKit schedule.
public struct ScheduleFormat: Equatable {
  public let locale: Locale
  public let english: Bool
  public let size: Int
  private let clock: Preferences.Clock?
  public init(_ settings: Preferences) {
    locale = settings.region.isEmpty ? .current : Locale(identifier: settings.region)
    english = settings.region.hasPrefix("en")
    clock = settings.clock
    size = min(24, max(10, settings.size))
  }
  public func time(_ date: Date, zone: TimeZone = .current) -> String {
    if let clock {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = zone
      let hour = calendar.component(.hour, from: date)
      let minute = calendar.component(.minute, from: date)
      if clock == .twentyFour { return String(format: "%02d:%02d", hour, minute) }
      let h = hour % 12 == 0 ? 12 : hour % 12
      return String(format: "%d:%02d", h, minute) + (hour < 12 ? " AM" : " PM")
    }
    var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
    style.timeZone = zone
    return date.formatted(style)
  }
  public func day(_ date: Date) -> String {
    date.formatted(.dateTime.locale(locale).weekday(.wide).year().month().day())
  }
  public func timestamp(_ date: Date) -> String { day(date) + " " + time(date) }
  public var allDay: String { english ? "All day" : "Todo el día" }
  public var help: String { english ? "Open the inspector" : "Abrir el inspector" }
  public func title(_ item: Item) -> String {
    let kind: String
    if item.task {
      kind =
        english
        ? (item.done ? "Completed task" : "Pending task")
        : (item.done ? "Tarea completada" : "Tarea pendiente")
    } else {
      kind = english ? "Event" : "Cita"
    }
    return kind + " · " + item.title + " · " + item.group
  }
  public func interval(_ item: Item) -> String {
    if item.allDay {
      let last = item.end.addingTimeInterval(-1)
      let multi = last > item.start && !Calendar.current.isDate(item.start, inSameDayAs: last)
      return day(item.start) + (multi ? " – " + day(last) : "") + " · " + allDay
    }
    let finish =
      Calendar.current.isDate(item.start, inSameDayAs: item.end)
      ? time(item.end) : timestamp(item.end)
    return timestamp(item.start) + " – " + finish
  }
}
