// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct Schedule: Identifiable, Equatable {
  public var id = UUID()
  public var name: String
  public var group: String?
  public var room = false
  public var zone = TimeZone.current.identifier
  public var start = 9, end = 18
  public var pause = 13, resume = 14
  public init(_ name: String, group: String? = nil) {
    self.name = name
    self.group = group
  }
  public enum Status: String {
    case free = "Libre"
    case busy = "Ocupado"
    case unknown = "Sin datos"
  }
  public func status(_ slot: Window, items: [Item], margin: Int) -> Status {
    guard let group, !group.isEmpty, let timeZone = TimeZone(identifier: zone),
      slot.start < slot.end
    else { return .unknown }
    var c = Calendar(identifier: .gregorian)
    c.timeZone = timeZone
    let day = c.startOfDay(for: slot.start)
    func at(_ h: Int) -> Date { c.date(bySettingHour: h, minute: 0, second: 0, of: day) ?? day }
    if !room {
      if c.isDateInWeekend(day) || slot.start < at(start) || slot.end > at(end) { return .busy }
      if pause < resume && slot.start < at(resume) && slot.end > at(pause) { return .busy }
    }
    let pad = Double(margin) * 60
    for row in items where row.group == group && row.busy && !row.task {
      if row.start.addingTimeInterval(-Double(row.travel) * 60 - pad) < slot.end
        && row.end.addingTimeInterval(pad) > slot.start
      {
        return .busy
      }
    }
    return .free
  }
}
public struct CommonSlot: Identifiable {
  public var id: Date { window.start }
  public let window: Window
  public let statuses: [Schedule.Status]
  public var available: Bool { !statuses.isEmpty && statuses.allSatisfy { $0 == .free } }
  public static func find(
    _ range: Range<Date>, people: [Schedule], items: [Item], minutes: Int, margin: Int
  ) -> [CommonSlot] {
    guard (1...1440).contains(minutes),
      range.upperBound.timeIntervalSince(range.lowerBound) <= 31 * 86400
    else { return [] }
    var cursor = range.lowerBound
    var results = [CommonSlot]()
    while cursor < range.upperBound {
      let slot = Window(cursor, cursor.addingTimeInterval(Double(minutes) * 60))
      if slot.end > range.upperBound { break }
      results.append(
        CommonSlot(
          window: slot, statuses: people.map { $0.status(slot, items: items, margin: margin) }))
      cursor = cursor.addingTimeInterval(900)
    }
    return results
  }
}
