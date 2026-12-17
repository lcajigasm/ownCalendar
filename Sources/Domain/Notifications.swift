// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct AlarmPlan: Codable, Equatable {
  public var mutedUntil: Date?
  public var quietFrom = 22, quietTo = 8, quiet = false, sound = true, redact = true
  public var snoozed: [String: Date] = [:]
  public var dismissed: Set<String> = []
  public var accountDefaults: [String: Int]?
  public var defaults: [String: Int] = [:]
  public init() {}
  public func adjusted(_ date: Date, calendar c: Calendar) -> Date {
    let candidate = max(date, mutedUntil ?? .distantPast)
    let hour = c.component(.hour, from: candidate)
    guard quiet, quietFrom != quietTo,
      quietFrom < quietTo
        ? hour >= quietFrom && hour < quietTo : hour >= quietFrom || hour < quietTo
    else { return candidate }
    return c.nextDate(
      after: candidate, matching: DateComponents(hour: quietTo, minute: 0),
      matchingPolicy: .nextTime) ?? candidate
  }
}
public struct Reminder: Identifiable {
  public let id: String
  public let item: Item
  public let date: Date
}
extension Agenda {
  public func reminders(
    now: Date, calendar: Calendar = .current, estimates: [String: RouteEstimate] = [:]
  ) -> [Reminder] {
    let plan = policy ?? AlarmPlan()
    var result: [Reminder] = []
    var seen = Set<String>()
    let range = now.addingTimeInterval(-7 * 86400)..<now.addingTimeInterval(366 * 86400)
    for raw in items where !raw.done && raw.remote == nil && raw.undated != true {
      let item = raw.displayed(in: calendar.timeZone)
      let series = item.frequency != .once
      let occurrences = series ? item.occurrences(range) : [item]
      let type =
        item.task
        ? "tarea" : item.uid.hasPrefix("contact-") ? "aniversario" : item.allDay ? "día" : "evento"
      for row in occurrences {
        func append(_ key: String, _ raw: Date) {
          guard !plan.dismissed.contains(key), seen.insert(key).inserted else { return }
          let trigger = plan.adjusted(plan.snoozed[key] ?? raw, calendar: calendar)
          if range.contains(trigger) { result.append(Reminder(id: key, item: row, date: trigger)) }
        }
        let account = row.identity?.account ?? "Local"
        let fallback = plan.accountDefaults?[account + "/" + type] ?? -1
        let offset = row.alert >= 0 ? row.alert : plan.defaults[row.group + "/" + type] ?? fallback
        let departure = row.departure(estimates[row.key])
        if let departure {
          let eta = estimates[row.key]
          let urgent = eta?.plan == row.activeRoute && departure <= now ? eta?.urgent : nil
          append(row.key + "/departure", urgent ?? departure)
        }
        if offset >= 0
          && departure != row.start.addingTimeInterval(-(Double(offset) + Double(row.travel)) * 60)
        {
          append(
            row.key + "/main",
            row.start.addingTimeInterval(-(Double(offset) + Double(row.travel)) * 60))
        }
        for alarm in row.alarms ?? [] {
          let key =
            (alarm.anchor == .absolute ? row.id.uuidString : row.key) + "/" + alarm.id.uuidString
          append(key, alarm.trigger(row))
        }
      }
    }
    return result.sorted { $0.date < $1.date }
  }
}
public struct CallDetails {
  public var url: URL?
  public var number: String?
  public var code: String?
  public init(_ item: Item) {
    let text = [item.conference ?? "", item.link, item.place, item.notes].joined(separator: "\n")
    func extract(_ pattern: String) -> String? {
      guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
        let result = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
        let range = Range(result.range(at: 1), in: text)
      else { return nil }
      return String(text[range])
    }
    if let address = extract(#"(https?://[^\s<>()]+)"#), let parsed = URL(string: address),
      parsed.host != nil
    {
      url = parsed
    }
    code = extract(
      #"(?:passcode|access code|contraseña|código(?: de acceso)?)\s*[:=]?\s*([a-z0-9_-]+)"#)
    number = extract(#"(?:tel:|teléfono:|dial:|llamar:)\s*(\+?[0-9][0-9 ()-]{5,}[0-9])"#)?.filter {
      $0.isNumber || $0 == "+"
    }
  }
}
