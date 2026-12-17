// SPDX-License-Identifier: MPL-2.0
import Foundation

struct WeekdaySelector {
  let day: Int
  let ordinal: Int?
  init?(_ raw: String) {
    guard let index = Exchange.weekdays.firstIndex(of: String(raw.suffix(2))) else { return nil }
    day = index + 1
    let prefix = raw.dropLast(2)
    if prefix.isEmpty {
      ordinal = nil
    } else {
      guard let value = Int(prefix), (-53...53).contains(value), value != 0 else { return nil }
      ordinal = value
    }
  }
}

private struct ExpansionKey: Hashable {
  let start: Date, end: Date, until: Date?, range: Range<Date>
  let zone: String, frequency: String, interval: Int, count: Int, first: Int
  let filters: [String: [Int]]
  let days: [String], positions: [Int], allDay: Bool
}
private final class ExpansionCache: @unchecked Sendable {
  static let shared = ExpansionCache()
  private let lock = NSLock()
  private var entries: [ExpansionKey: [Date]] = [:]
  func read(_ key: ExpansionKey) -> [Date]? {
    lock.lock()
    defer { lock.unlock() }
    return entries[key]
  }
  func write(_ dates: [Date], for key: ExpansionKey) {
    guard dates.count <= 512 else { return }
    lock.lock()
    defer { lock.unlock() }
    if entries.count >= 512 { entries.removeAll(keepingCapacity: true) }
    entries[key] = dates
  }
}

extension Item {
  func recurrenceStarts(_ range: Range<Date>) -> [Date] {
    var c = calendar
    c.firstWeekday = weekStart ?? 2
    let days =
      byDay
      ?? (frequency == .monthly && (1...7).contains(lastWeekday ?? 0)
        ? ["-1" + Exchange.weekdays[(lastWeekday ?? 1) - 1]] : [])
    let positions = setPositions ?? []
    let filters = recurrenceFilters ?? [:]
    let key = ExpansionKey(
      start: start, end: end, until: until, range: range,
      zone: customZoneName ?? c.timeZone.identifier,
      frequency: frequency.rawValue, interval: interval, count: count, first: c.firstWeekday,
      filters: filters, days: days, positions: positions, allDay: allDay)
    if let cached = ExpansionCache.shared.read(key) { return cached }
    let selectors = days.compactMap(WeekdaySelector.init)
    let unit: Calendar.Component
    switch frequency {
    case .once: return [start]
    case .daily: unit = .day
    case .weekly: unit = .weekOfYear
    case .monthly: unit = .month
    case .yearly: unit = .year
    }
    guard let anchor = c.dateInterval(of: unit, for: start)?.start else { return [] }
    let clock = c.dateComponents([.hour, .minute, .second, .nanosecond], from: start)
    let lower = range.lowerBound.addingTimeInterval(
      -max(0, end.timeIntervalSince(start)) - (allDay ? 86400 : 0))
    let distance = c.dateComponents([unit], from: anchor, to: lower).value(for: unit) ?? 0
    let first = count > 0 ? 0 : max(0, distance / interval - 3)
    var result: [Date] = []
    var seen = 0
    var budget = 500000
    let last = until ?? Date.distantFuture
    periods: for n in first..<(first + 100000) {
      guard let base = c.date(byAdding: unit, value: n * interval, to: anchor),
        base < range.upperBound.addingTimeInterval(customZone == nil ? 0 : 172800),
        base <= last.addingTimeInterval(customZone == nil ? 0 : 172800)
      else { break }
      var candidates: [Date] = []
      if selectors.isEmpty && filters.isEmpty {
        guard let d = c.date(byAdding: unit, value: n * interval, to: start) else { break }
        if (unit == .month || unit == .year)
          && c.component(.day, from: d) != c.component(.day, from: start)
        {
          continue
        }
        if !allDay && c.component(.hour, from: d) != clock.hour { continue }
        candidates = [d]
      } else {
        guard let stop = c.date(byAdding: unit, value: 1, to: base),
          let length = c.dateComponents([.day], from: base, to: stop).day
        else { break }
        let origin = c.dateComponents([.weekday, .day, .month], from: start)
        for offset in 0..<length {
          budget -= 1
          if budget < 0 { break periods }
          guard let civil = c.date(byAdding: .day, value: offset, to: base) else { continue }
          var parts = c.dateComponents([.year, .month, .day, .weekday], from: civil)
          guard let month = parts.month, let day = parts.day, let weekday = parts.weekday else {
            continue
          }
          if let months = filters["BYMONTH"], !months.contains(month) { continue }
          if let yearDays = filters["BYYEARDAY"],
            !yearDays.contains(offset + 1) && !yearDays.contains(offset - length)
          {
            continue
          }
          let monthLength = c.range(of: .day, in: .month, for: civil)?.count ?? 31
          if let monthDays = filters["BYMONTHDAY"],
            !monthDays.contains(day) && !monthDays.contains(day - monthLength - 1)
          {
            continue
          }
          if selectors.isEmpty {
            if unit == .weekOfYear && weekday != origin.weekday { continue }
            if filters["BYMONTHDAY"] == nil && filters["BYYEARDAY"] == nil {
              if (unit == .month || unit == .year) && day != origin.day { continue }
              if unit == .year && filters["BYMONTH"] == nil && month != origin.month { continue }
            }
          } else {
            let ordinalInMonth = unit == .month || (unit == .year && filters["BYMONTH"] != nil)
            let index = ordinalInMonth ? day - 1 : offset
            let size = ordinalInMonth ? monthLength : length
            guard
              selectors.contains(where: { rule in
                rule.day == weekday
                  && (rule.ordinal == nil || rule.ordinal == index / 7 + 1
                    || rule.ordinal == -((size - index - 1) / 7 + 1))
              })
            else { continue }
          }
          parts.weekday = nil
          parts.nanosecond = clock.nanosecond
          for hour in filters["BYHOUR"] ?? [clock.hour ?? 0] {
            for minute in filters["BYMINUTE"] ?? [clock.minute ?? 0] {
              for second in filters["BYSECOND"] ?? [clock.second ?? 0] {
                budget -= 1
                if budget < 0 { break periods }
                parts.hour = hour
                parts.minute = minute
                parts.second = second
                guard let d = c.date(from: parts), c.isDate(d, inSameDayAs: civil),
                  c.component(.hour, from: d) == hour, c.component(.minute, from: d) == minute
                else { continue }
                candidates.append(d)
              }
            }
          }
        }
      }
      if let customZone {
        let offset = Double(customZone.offset(at: start))
        candidates = candidates.compactMap { customZone.instant($0.addingTimeInterval(offset)) }
      }
      if !positions.isEmpty {
        let indexes = Set(
          positions.filter { (-366...366).contains($0) && $0 != 0 }.map {
            $0 > 0 ? $0 - 1 : candidates.count + $0
          })
        candidates = indexes.sorted().compactMap {
          candidates.indices.contains($0) ? candidates[$0] : nil
        }
      }
      if n == 0 { candidates = [start] + candidates.filter { $0 > start } }
      for d in candidates {
        if d >= range.upperBound || d > last { break periods }
        seen += 1
        if count > 0 && seen > count { break periods }
        if d >= lower { result.append(d) }
      }
    }
    ExpansionCache.shared.write(result, for: key)
    return result
  }
}
extension Item {
  static let filterRanges = [
    "BYMONTH": 1...12, "BYMONTHDAY": (-31)...31, "BYHOUR": 0...23, "BYMINUTE": 0...59,
    "BYSECOND": 0...59, "BYYEARDAY": (-366)...366,
  ]
  package var validRecurrenceFields: Bool {
    for (name, values) in recurrenceFilters ?? [:] {
      guard let range = Self.filterRanges[name], !values.isEmpty, values.count <= 732,
        values.allSatisfy(range.contains)
      else { return false }
      if range.lowerBound < 0 && values.contains(0) { return false }
      if name == "BYMONTHDAY" && frequency == .weekly { return false }
      if name == "BYYEARDAY" && frequency != .yearly { return false }
      if allDay && ["BYHOUR", "BYMINUTE", "BYSECOND"].contains(name) { return false }
    }
    guard (1...7).contains(weekStart ?? 2), (byDay?.count ?? 0) <= 366,
      (setPositions?.count ?? 0) <= 732
    else { return false }
    return (byDay ?? []).allSatisfy { WeekdaySelector($0) != nil }
      && (setPositions ?? []).allSatisfy { (-366...366).contains($0) && $0 != 0 }
  }
}
