// SPDX-License-Identifier: MPL-2.0
import Foundation

extension Exchange {
  // Resolve embedded identifiers before ImportPreview splits the file into individual events.
  static func resolveZones(_ text: String, custom: inout [String: EmbeddedZone]) throws -> String {
    guard text.contains("BEGIN:VTIMEZONE") else { return text }
    let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
      of: "\n ", with: ""
    ).replacingOccurrences(of: "\n\t", with: "").components(separatedBy: "\n")
    var aliases: [String: String] = [:]
    var definition: [String] = []
    var embedded = false
    var id = ""
    var location = ""
    var offsets = Set<String>()
    var output: [String] = []
    let invalid = Failure("Zona horaria incrustada no compatible")
    for line in lines {
      if line == "BEGIN:VTIMEZONE" {
        guard !embedded else { throw invalid }
        embedded = true
        definition = []
        id = ""
        location = ""
        offsets = []
      } else if line == "END:VTIMEZONE" {
        guard embedded, !id.isEmpty, aliases[id] == nil else { throw invalid }
        embedded = false
        if let zone = TimeZone(identifier: id) ?? TimeZone(identifier: location) {
          aliases[id] = zone.identifier
        } else if offsets.count == 1, let offset = offsets.first, offset.count == 5,
          let sign = offset.first, sign == "+" || sign == "-",
          let h = Int(offset.dropFirst().prefix(2)), let m = Int(offset.suffix(2)),
          (0...18).contains(h), (0...59).contains(m),
          let zone = TimeZone(secondsFromGMT: (sign == "-" ? -1 : 1) * (3600 * h + 60 * m))
        {
          aliases[id] = zone.identifier
        } else {
          guard custom.count < 64 else { throw invalid }
          let zone = try EmbeddedZone(definition)
          custom[zone.id] = zone
          aliases[id] = zone.id
        }
      } else if embedded {
        if !line.hasPrefix("TZID:") { definition.append(line) }
        if line.hasPrefix("TZID:") { id = String(line.dropFirst(5)) }
        if line.hasPrefix("X-LIC-LOCATION:") { location = String(line.dropFirst(15)) }
        if line.hasPrefix("TZOFFSETTO:") { offsets.insert(String(line.dropFirst(11))) }
      } else {
        output.append(line)
      }
    }
    guard !embedded else { throw invalid }
    return output.map { line in
      guard let colon = line.firstIndex(of: ":"), line[..<colon].contains(";TZID=") else {
        return line
      }
      let fields = line[..<colon].components(separatedBy: ";").map { field in
        guard field.hasPrefix("TZID="),
          let zone = aliases[
            String(field.dropFirst(5)).trimmingCharacters(in: CharacterSet(charactersIn: "\""))]
        else { return field }
        return "TZID=" + zone
      }
      return fields.joined(separator: ";") + line[colon...]
    }.joined(separator: "\n")
  }

  static func zoneLines(_ items: [Item]) -> [String] {
    var embedded: [String: EmbeddedZone] = [:]
    var bounds: [String: ClosedRange<Date>] = [:]
    for item in items where !item.allDay && item.floating != true {
      if let zone = item.customZone { embedded[zone.id] = zone }
      let from = min(item.start, item.extraDates?.min() ?? item.start)
      let finish = max(item.end, item.extraDates?.max() ?? item.end)
      let through =
        item.frequency == .once
        ? finish : max(finish, item.until ?? item.start.addingTimeInterval(10 * 366 * 86400))
      for id in [item.zone, item.arrivalZone].compactMap({ $0 }) {
        let old = bounds[id]
        bounds[id] = min(old?.lowerBound ?? from, from)...max(old?.upperBound ?? through, through)
      }
    }
    var lines: [String] = []
    for id in embedded.keys.sorted() {
      lines +=
        ["BEGIN:VTIMEZONE", "TZID:" + id] + (embedded[id]?.definition ?? []) + ["END:VTIMEZONE"]
    }
    let fmt = formatter(TimeZone(secondsFromGMT: 0)!, false)
    func offset(_ seconds: Int) -> String {
      String(
        format: "%@%02d%02d", seconds < 0 ? "-" : "+", abs(seconds) / 3600, abs(seconds) / 60 % 60)
    }
    for id in bounds.keys.sorted() {
      guard let zone = TimeZone(identifier: id), let range = bounds[id] else { continue }
      lines += ["BEGIN:VTIMEZONE", "TZID:" + id, "X-LIC-LOCATION:" + id]
      var cursor = range.lowerBound.addingTimeInterval(-366 * 86400)
      var previous = zone.secondsFromGMT(for: cursor)
      func transition(_ instant: Date) {
        let current = zone.secondsFromGMT(for: instant)
        let kind = zone.isDaylightSavingTime(for: instant) ? "DAYLIGHT" : "STANDARD"
        lines += [
          "BEGIN:" + kind,
          "DTSTART:" + fmt.string(from: instant.addingTimeInterval(Double(previous))),
          "TZOFFSETFROM:" + offset(previous), "TZOFFSETTO:" + offset(current), "END:" + kind,
        ]
        previous = current
      }
      transition(cursor)
      for _ in 0..<200 {
        guard let next = zone.nextDaylightSavingTimeTransition(after: cursor), next > cursor,
          next <= range.upperBound.addingTimeInterval(366 * 86400)
        else { break }
        transition(next)
        cursor = next
      }
      lines.append("END:VTIMEZONE")
    }
    return lines
  }
}
