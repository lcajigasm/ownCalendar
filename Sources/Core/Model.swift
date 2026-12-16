import Foundation

public enum Frequency: String, Codable, CaseIterable {
  case once = "Una vez"
  case daily = "Diaria"
  case weekly = "Semanal"
  case monthly = "Mensual"
  case yearly = "Anual"
}

public struct Item: Identifiable, Codable, Equatable {
  public var id = UUID()
  public var uid = UUID().uuidString
  public var title = "", notes = "", place = "", link = "", group = "Personal", tags = ""
  public var start: Date, end: Date
  public var floating: Bool?
  public var unmapped: [String]?
  public var zone = TimeZone.current.identifier
  public var allDay = false, task = false, done = false, busy = true, hidden = false,
    confidential = false
  public var priority = 0, alert = -1, travel = 0
  public var frequency = Frequency.once
  public var interval = 1, count = 0
  public var until: Date?
  public var details: LocalDetails?
  public var identity: RemoteKey?
  public var sequence: Int?
  public var comment: String?
  public var participants: [Attendee]?
  public var attachments: [Attachment]?
  public var alarms: [Alarm]?
  public var conference: String?
  public var status: String?
  public var rank: Int?
  public var latitude: Double?
  public var longitude: Double?
  public var section: String?
  public var parent: UUID?
  public var progress: Int?
  public var undated: Bool?
  public var guests: [String]?
  public var afterCompletion: Bool?
  public var successor: UUID?
  public var extraDates: [Date]?
  public var lastWeekday: Int?
  public var arrivalZone: String?
  public var excluded: [Date] = []
  public var original: Date?
  public var remote: String?
  public init(_ title: String = "", at date: Date = Date()) {
    self.title = title
    start = Date(timeIntervalSince1970: floor(date.timeIntervalSince1970 / 60) * 60)
    end = start.addingTimeInterval(3600)
  }
  public var calendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone) ?? .current
    return c
  }
  public func moved(to date: Date) -> Self {
    var copy = self
    copy.end = date.addingTimeInterval(end.timeIntervalSince(start))
    copy.start = date
    return copy
  }
  public func occurrences(_ range: Range<Date>) -> [Item] {
    guard interval > 0 && interval <= 999 else { return [] }
    var additional = Set(extraDates ?? []).subtracting(excluded).map { moved(to: $0) }.filter {
      $0.start < range.upperBound && $0.end > range.lowerBound
    }
    if frequency == .once || (task && afterCompletion == true) {
      if start < range.upperBound && end > range.lowerBound && !excluded.contains(start) {
        additional.append(self)
      }
      return additional.sorted { $0.start < $1.start }
    }
    let c = calendar
    let unit: Calendar.Component = [
      .daily: .day, .weekly: .weekOfYear, .monthly: .month, .yearly: .year,
    ][frequency]!
    var result: [Item] = []
    var seen = 0
    for n in 0..<100000 {
      guard var d = c.date(byAdding: unit, value: n * interval, to: start) else { break }
      if unit == .month, let weekday = lastWeekday, n > 0 {
        guard let month = c.dateInterval(of: .month, for: d),
          let last = c.date(byAdding: .day, value: -1, to: month.end),
          let day = c.date(
            byAdding: .day, value: -((c.component(.weekday, from: last) - weekday + 7) % 7),
            to: last),
          let aligned = c.date(
            bySettingHour: c.component(.hour, from: start),
            minute: c.component(.minute, from: start), second: c.component(.second, from: start),
            of: day)
        else { continue }
        d = aligned
      }
      if d >= range.upperBound || d > (until ?? .distantFuture) { break }
      if !allDay && c.component(.hour, from: d) != c.component(.hour, from: start) { continue }
      if ((unit == .month && lastWeekday == nil) || unit == .year)
        && c.component(.day, from: d) != c.component(.day, from: start)
      {
        continue
      }
      seen += 1
      if count > 0 && seen > count { break }
      if excluded.contains(d) { continue }
      var row = moved(to: d)
      if allDay {
        row.end =
          c.date(
            byAdding: .day, value: c.dateComponents([.day], from: start, to: end).day ?? 1, to: d)
          ?? row.end
      }
      if row.end > range.lowerBound { result.append(row) }
    }
    let generated = Set(result.map(\.start))
    return (result + additional.filter { !generated.contains($0.start) }).sorted {
      $0.start < $1.start
    }
  }
  public func matches(_ query: String) -> Bool {
    let content = [title, notes, place, link, group, tags].joined(separator: " ")
    return query.split(separator: " ").allSatisfy { content.localizedStandardContains(String($0)) }
  }
  public var key: String { id.uuidString + "/" + String(start.timeIntervalSince1970) }
}
public struct Agenda: Codable, Equatable {
  public var items: [Item] = []
  public var colors: [String: String]?
  public var eventGroup: String?
  public var taskGroup: String?
  public var checkpoints: [String: SharedRevision]?
  public var preferences: Preferences?
  public var policy: AlarmPlan?
  public var mirrors: [Mirror]?
  public var inbox: [Invitation]?
  public var templates: [Item] = []
  public var suggestions: [String]?
  public var filters: [String: String] = [:]
  public init() {}
  public mutating func save(_ item: Item) {
    if let index = items.firstIndex(where: { $0.id == item.id }) {
      items[index] = item
    } else {
      items.append(item)
    }
  }
  public mutating func replace(_ occurrence: Item, with edited: Item?, single: Bool) {
    guard let index = items.firstIndex(where: { $0.id == occurrence.id }) else { return }
    if single && items[index].frequency != .once {
      items[index].excluded.append(occurrence.start)
      if var row = edited {
        row.id = UUID()
        row.original = occurrence.start
        row.frequency = .once
        row.extraDates = nil
        row.lastWeekday = nil
        row.excluded = []
        save(row)
      }
    } else if let edited {
      save(edited)
    } else {
      items.removeAll {
        $0.id == occurrence.id || (occurrence.original == nil && $0.uid == occurrence.uid)
      }
    }
  }
  public func rows(_ range: Range<Date>) -> [Item] {
    let actual = items.filter { !($0.task && $0.undated == true) }
    var rows = actual.flatMap { $0.occurrences(range) }
    for rule in mirrors ?? [] {
      let margin = TimeInterval(rule.padding) * 60
      guard margin >= 0 && margin <= 86400 else { continue }
      let wider =
        range.lowerBound.addingTimeInterval(-margin)..<range.upperBound.addingTimeInterval(margin)
      rows += actual.filter { $0.group == rule.source }.flatMap { $0.occurrences(wider) }.compactMap
      { rule.block($0) }
    }
    return rows.sorted { $0.start < $1.start }
  }
}
public func durations(_ items: [Item], in range: Range<Date>) -> (total: Int, occupied: Int) {
  var total = 0.0
  var occupied = 0.0
  var cursor = range.lowerBound
  for row in items.filter({ $0.busy && !$0.task && !$0.allDay }).sorted(by: { $0.start < $1.start })
  {
    let a = max(range.lowerBound, row.start)
    let b = min(range.upperBound, row.end)
    total += max(0, b.timeIntervalSince(a))
    occupied += max(0, b.timeIntervalSince(max(cursor, a)))
    cursor = max(cursor, b)
  }
  return (Int(total / 60), Int(occupied / 60))
}
