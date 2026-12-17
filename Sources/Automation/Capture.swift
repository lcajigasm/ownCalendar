// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public func capture(_ input: String, now: Date = Date(), calendar c: Calendar = .current) -> Item {
  var title = input
  func take(_ pattern: String) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
      let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)),
      let range = Range(match.range, in: title)
    else { return nil }
    let groups = (0..<match.numberOfRanges).map { i in
      Range(match.range(at: i), in: title).map { String(title[$0]) } ?? ""
    }
    title.replaceSubrange(range, with: " ")
    return groups
  }
  let group = take(#"(?:^|\s)#([\p{L}0-9_-]+)"#)?[1]
  let minutes = take(#"(?:^|\s)!(\d{1,4})m?\b"#)?[1]
  let tz = take(#"(?:^|\s)@([A-Za-z_]+/[A-Za-z_]+)\b"#)?[1]
  var c = c
  if let tz, let zone = TimeZone(identifier: tz) { c.timeZone = zone }
  var day = now
  let task = take(#"^(?:tarea|task|todo)\s*:?\s+"#) != nil
  var frequency = Frequency.once
  var interval = 1
  if let repeatWord = take(
    #"\b(cada día|diariamente|daily|every day|cada semana|weekly|every week|cada mes|monthly|every month|cada año|yearly|every year)\b"#
  )?[1].lowercased() {
    switch repeatWord {
    case "cada día", "diariamente", "daily", "every day": frequency = .daily
    case "cada semana", "weekly", "every week": frequency = .weekly
    case "cada mes", "monthly", "every month": frequency = .monthly
    default: frequency = .yearly
    }
  }
  if let offset = take(#"\b(?:en|in) (\d{1,3}) (?:días?|days?)\b"#), let count = Int(offset[1]) {
    day = c.date(byAdding: .day, value: count, to: now) ?? now
  } else if take(#"\b(pasado mañana|day after tomorrow)\b"#) != nil {
    day = c.date(byAdding: .day, value: 2, to: now) ?? now
  } else if take(#"\b(hoy|today)\b"#) != nil {
    day = now
  } else if take(#"\b(mañana|tomorrow)\b"#) != nil {
    day = c.date(byAdding: .day, value: 1, to: now) ?? now
  } else if let m = take(
    #"\b(?:(cada|every|el próximo|next)\s+)?(?:(dos|two)\s+)?(lunes|martes|miércoles|jueves|viernes|sábado|domingo|monday|tuesday|wednesday|thursday|friday|saturday|sunday)s?\b"#
  ) {
    let names = [
      "domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "sunday", "monday",
      "tuesday", "wednesday", "thursday", "friday", "saturday",
    ]
    let target = (names.firstIndex(of: m[3].lowercased()) ?? 0) % 7 + 1
    day =
      c.date(
        byAdding: .day, value: (target - c.component(.weekday, from: now) + 6) % 7 + 1, to: now)
      ?? now
    if ["cada", "every"].contains(m[1].lowercased()) {
      frequency = .weekly
      interval = m[2].isEmpty ? 1 : 2
    }
  }
  let time = take(
    #"\b(?:de |a las |at |from )([01]?\d|2[0-3])(?::([0-5]\d))?(?: (?:a|to) ([01]?\d|2[0-3])(?::([0-5]\d))?)?\b"#
  )
  func clock(_ index: Int, on target: Date) -> Date? {
    guard let time, let h = Int(time[index]) else { return nil }
    return c.date(bySettingHour: h, minute: Int(time[index + 1]) ?? 0, second: 0, of: target)
  }
  var row = Item(at: clock(1, on: day) ?? day)
  if let group { row.group = group }
  if let minutes { row.alert = Int(minutes) ?? -1 }
  row.zone = c.timeZone.identifier
  if let end = clock(3, on: day) {
    row.end =
      end > row.start
      ? end : c.date(byAdding: .day, value: 1, to: day).flatMap { clock(3, on: $0) } ?? row.end
  }
  row.place = take(#"\b(?:en|in) (.+)$"#)?[1] ?? ""
  row.title = title.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
  row.task = task
  row.frequency = frequency
  row.interval = interval
  return row
}

public func ambiguity(_ input: String) -> String? {
  if input.range(of: #"\b\d{1,2}/\d{1,2}\b"#, options: .regularExpression) != nil {
    return "Fecha numérica ambigua. Elige la fecha en el editor."
  }
  if input.range(
    of: #"\b(?:a las|at) (?:[1-9]|1[0-2])\b"#, options: [.regularExpression, .caseInsensitive])
    != nil
  {
    return "Se interpreta en formato de 24 horas. Comprueba la hora."
  }
  return nil
}
