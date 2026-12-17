// SPDX-License-Identifier: MPL-2.0
import CryptoKit
import Foundation

// Civil times are represented on a UTC calendar until the applicable offset is known.
struct EmbeddedZone: Codable, Equatable {
  struct Change: Codable, Equatable {
    let instant: Date
    let before: Int
    let after: Int
  }
  let definition: [String]
  let changes: [Change]
  let id: String
  static let utc = TimeZone(secondsFromGMT: 0)!
  init(_ lines: [String]) throws {
    let invalid = Failure("Transiciones VTIMEZONE no válidas")
    guard lines.count <= 4096, lines.allSatisfy({ !$0.contains(where: { $0.isNewline }) }) else {
      throw invalid
    }
    let formatter = Exchange.formatter(Self.utc, false)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = Self.utc
    func offset(_ raw: String?) throws -> Int {
      guard let raw, raw.count == 5, let sign = raw.first, sign == "+" || sign == "-",
        let hours = Int(raw.dropFirst().prefix(2)), let minutes = Int(raw.suffix(2)),
        (0...18).contains(hours), (0...59).contains(minutes), hours * 60 + minutes <= 1080
      else { throw invalid }
      return (sign == "-" ? -1 : 1) * (hours * 3600 + minutes * 60)
    }
    var changes: [Change] = []
    var fields: [String: String] = [:]
    var kind: String?
    var dates: [String] = []
    for line in lines {
      let pair = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
      guard pair.count == 2 else { throw invalid }
      let name = String(pair[0])
      let value = String(pair[1])
      if name == "BEGIN" {
        guard kind == nil, value == "STANDARD" || value == "DAYLIGHT" else { throw invalid }
        kind = value
        fields = [:]
        dates = []
      } else if name == "END" {
        guard kind == value, let raw = fields["DTSTART"], let start = formatter.date(from: raw)
        else { throw invalid }
        kind = nil
        let before = try offset(fields["TZOFFSETFROM"])
        let after = try offset(fields["TZOFFSETTO"])
        func add(_ local: Date) throws {
          guard changes.count < 4096 else { throw invalid }
          changes.append(
            Change(instant: local.addingTimeInterval(-Double(before)), before: before, after: after)
          )
        }
        try add(start)
        for date in dates {
          guard let d = formatter.date(from: date) else { throw invalid }
          try add(d)
        }
        if let recurrence = fields["RRULE"] {
          var rule: [String: String] = [:]
          for entry in recurrence.components(separatedBy: ";") {
            let parts = entry.components(separatedBy: "=")
            guard parts.count == 2,
              ["FREQ", "BYMONTH", "BYDAY", "BYMONTHDAY", "UNTIL", "INTERVAL", "COUNT"].contains(
                parts[0]), rule[parts[0]] == nil
            else { throw invalid }
            rule[parts[0]] = parts[1]
          }
          guard rule["FREQ"] == "YEARLY",
            let month = Int(rule["BYMONTH"] ?? String(calendar.component(.month, from: start))),
            (1...12).contains(month),
            let step = Int(rule["INTERVAL"] ?? "1"), (1...999).contains(step),
            let count = Int(rule["COUNT"] ?? "9999"), count > 0
          else { throw invalid }
          var limit = Date.distantFuture
          if let until = rule["UNTIL"] {
            guard
              let parsed = formatter.date(
                from: until.hasSuffix("Z") ? String(until.dropLast()) : until)
            else { throw invalid }
            limit = parsed.addingTimeInterval(until.hasSuffix("Z") ? Double(before) : 0)
          }
          let year = calendar.component(.year, from: start)
          var parts = calendar.dateComponents([.hour, .minute, .second], from: start)
          parts.month = month
          var remaining = count - 1
          for y in stride(from: year, through: max(2400, year + 400), by: step) {
            if remaining == 0 { break }
            parts.year = y
            parts.day = 1
            guard let first = calendar.date(from: parts),
              let length = calendar.range(of: .day, in: .month, for: first)?.count
            else { throw invalid }
            if first > limit { break }
            if let weekday = rule["BYDAY"] {
              guard let selector = WeekdaySelector(weekday), let n = selector.ordinal,
                (-5...5).contains(n), rule["BYMONTHDAY"] == nil
              else { throw invalid }
              let startDay = calendar.component(.weekday, from: first)
              let firstMatch = 1 + (selector.day - startDay + 7) % 7
              parts.day =
                n > 0
                ? firstMatch + 7 * (n - 1) : firstMatch + 7 * ((length - firstMatch) / 7 + n + 1)
            } else {
              guard
                let day = Int(rule["BYMONTHDAY"] ?? String(calendar.component(.day, from: start))),
                day != 0, (-31...31).contains(day)
              else { throw invalid }
              parts.day = day > 0 ? day : length + 1 + day
            }
            guard let d = calendar.date(from: parts), calendar.component(.month, from: d) == month,
              d > start, d <= limit
            else { continue }
            try add(d)
            remaining -= 1
          }
        }
      } else if name == "RDATE" {
        dates += value.components(separatedBy: ",")
      } else if ["DTSTART", "TZOFFSETFROM", "TZOFFSETTO", "RRULE"].contains(name) {
        guard kind != nil, fields[name] == nil else { throw invalid }
        fields[name] = value
      }
    }
    guard kind == nil, !changes.isEmpty else { throw invalid }
    self.changes = changes.sorted { $0.instant < $1.instant }
    definition = lines
    id =
      "OwnCalendar/"
      + SHA256.hash(data: Data(lines.joined(separator: "\n").utf8)).prefix(16).map {
        String(format: "%02x", $0)
      }.joined()
  }
  func offset(at instant: Date) -> Int {
    var low = 0
    var high = changes.count
    while low < high {
      let mid = (low + high) / 2
      if changes[mid].instant <= instant { low = mid + 1 } else { high = mid }
    }
    return low == 0 ? changes.first?.before ?? 0 : changes[low - 1].after
  }
  func instant(_ local: Date) -> Date? {
    let earlier = offset(at: local.addingTimeInterval(-86400))
    let first = local.addingTimeInterval(-Double(earlier))
    if offset(at: first) == earlier { return first }
    let later = offset(at: local.addingTimeInterval(86400))
    let second = local.addingTimeInterval(-Double(later))
    return offset(at: second) == later ? second : nil
  }
}
extension Item {
  var customZone: EmbeddedZone? { embeddedZone?.id == zone ? embeddedZone : nil }
  public var customZoneName: String? { customZone?.id }
  public var endTimeZone: TimeZone {
    if let arrivalZone, let tz = TimeZone(identifier: arrivalZone) { return tz }
    if let customZone, let tz = TimeZone(secondsFromGMT: customZone.offset(at: end)) { return tz }
    return calendar.timeZone
  }
}
extension Item {
  package var validEmbeddedZone: Bool {
    guard let embeddedZone else { return true }
    return (try? EmbeddedZone(embeddedZone.definition)) == embeddedZone
  }
}
