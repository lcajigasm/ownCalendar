// SPDX-License-Identifier: MPL-2.0
import Foundation

public enum Exchange {
  static let weekdays = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
  static let rules: [Frequency: String] = [
    .daily: "DAILY", .weekly: "WEEKLY", .monthly: "MONTHLY", .yearly: "YEARLY",
  ]
  static func formatter(_ zone: TimeZone, _ civil: Bool) -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = civil ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss"
    return f
  }
  static func escape(_ value: String) -> String {
    value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\r", with: "")
      .replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: ",", with: "\\,")
      .replacingOccurrences(of: ";", with: "\\;")
  }
  static func decode(_ value: String) -> String {
    var result = ""
    var slash = false
    for ch in value {
      if slash {
        result.append(ch == "n" || ch == "N" ? "\n" : ch)
        slash = false
      } else if ch == "\\" {
        slash = true
      } else {
        result.append(ch)
      }
    }
    return result
  }
  public static func ics(_ items: [Item]) -> String {
    var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//ownCalendar//Mac//ES"]
    lines += zoneLines(items)
    let utc = formatter(TimeZone(secondsFromGMT: 0)!, false)
    for row in items {
      let kind = row.task ? "VTODO" : "VEVENT"
      let f = formatter(row.calendar.timeZone, row.allDay)
      func localString(_ date: Date) -> String {
        if let custom = row.customZone, !row.allDay {
          return utc.string(from: date.addingTimeInterval(Double(custom.offset(at: date))))
        }
        return f.string(from: date)
      }
      let suffix =
        row.allDay
        ? ";VALUE=DATE:"
        : row.floating == true
          ? ":" : ";TZID=\(row.customZoneName ?? row.calendar.timeZone.identifier):"
      let arrival = row.arrivalZone.flatMap { TimeZone(identifier: $0) }
      let finish =
        !row.allDay && arrival != nil
        ? ";TZID=" + arrival!.identifier + ":" + formatter(arrival!, false).string(from: row.end)
        : suffix + localString(row.end)
      lines += [
        "BEGIN:" + kind, "UID:" + escape(row.uid), "DTSTAMP:" + utc.string(from: Date()) + "Z",
        "SUMMARY:" + escape(row.title), "DESCRIPTION:" + escape(row.notes),
        "LOCATION:" + escape(row.place), "URL:" + escape(row.link),

        "CLASS:" + (row.confidential ? "PRIVATE" : "PUBLIC"),
        "TRANSP:" + (row.busy ? "OPAQUE" : "TRANSPARENT"),
      ]
      if !row.task || row.undated != true {
        lines += [
          "DTSTART" + suffix + localString(row.start), (row.task ? "DUE" : "DTEND") + finish,
        ]
      }
      if row.task {
        lines += [
          "PRIORITY:" + String(row.priority),
          "PERCENT-COMPLETE:" + String(row.done ? 100 : row.progress ?? 0),
        ]
      }
      if let sequence = row.sequence { lines.append("SEQUENCE:" + String(sequence)) }
      if let comment = row.comment { lines.append("COMMENT:" + escape(comment)) }
      if row.status == "CANCELLED" { lines.append("STATUS:CANCELLED") }
      for person in row.participants ?? [] {
        let address = ":mailto:" + escape(person.address)
        if person.role == .organizer {
          lines.append("ORGANIZER" + address)
          continue
        }
        let role: String
        switch person.role {
        case .optional: role = "ROLE=OPT-PARTICIPANT"
        case .room: role = "CUTYPE=ROOM"
        case .equipment: role = "CUTYPE=RESOURCE"
        default: role = "ROLE=REQ-PARTICIPANT"
        }
        let response =
          ["ACCEPTED", "DECLINED", "TENTATIVE"].contains(person.response)
          ? person.response : "NEEDS-ACTION"
        lines.append("ATTENDEE;" + role + ";PARTSTAT=" + response + address)
      }
      for field in row.unmapped ?? [] {
        if !field.contains("\n") && !field.contains("\r")
          && !["BEGIN", "END", "METHOD"].contains(
            field.uppercased().components(separatedBy: ":")[0])
        {
          lines.append(field)
        }
      }
      if row.done { lines.append("STATUS:COMPLETED") }
      if let original = row.original {
        lines.append("RECURRENCE-ID" + suffix + localString(original))
      }
      if let rule = rules[row.frequency] {
        var line = "RRULE:FREQ=\(rule);INTERVAL=\(row.interval)"
        if row.count > 0 {
          line += ";COUNT=\(row.count)"
        } else if let end = row.until {
          line += ";UNTIL=" + (row.allDay ? localString(end) : utc.string(from: end) + "Z")
        }
        if let first = row.weekStart, (1...7).contains(first) {
          line += ";WKST=" + weekdays[first - 1]
        }
        if let days = row.byDay, days.allSatisfy({ WeekdaySelector($0) != nil }) {
          line += ";BYDAY=" + days.joined(separator: ",")

        } else if row.frequency == .monthly, let day = row.lastWeekday, (1...7).contains(day) {
          line += ";BYDAY=-1" + weekdays[day - 1]
        }
        for (name, values) in (row.recurrenceFilters ?? [:]).sorted(by: { $0.key < $1.key })
        where Item.filterRanges[name] != nil {
          line += ";" + name + "=" + values.map(String.init).joined(separator: ",")
        }
        if let positions = row.setPositions {
          line += ";BYSETPOS=" + positions.map(String.init).joined(separator: ",")
        }
        lines.append(line)
      }
      for ex in row.excluded { lines.append("EXDATE" + suffix + localString(ex)) }
      for extra in row.extraDates ?? [] { lines.append("RDATE" + suffix + localString(extra)) }
      if row.alert >= 0 {
        lines += [
          "BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:" + escape(row.title),
          "TRIGGER:-PT\(row.alert)M", "END:VALARM",
        ]
      }
      for alert in row.alarms ?? [] {
        let trigger: String
        switch alert.anchor {
        case .absolute: trigger = "TRIGGER;VALUE=DATE-TIME:" + utc.string(from: alert.date) + "Z"
        case .start, .end:
          trigger =
            "TRIGGER;RELATED=" + (alert.anchor == .end ? "END" : "START") + ":"
            + (alert.minutes < 0 ? "" : "-") + "PT" + String(alert.minutes.magnitude) + "M"
        }
        lines += [
          "BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:" + escape(row.title), trigger,
          "END:VALARM",
        ]
      }
      lines.append("END:" + kind)
    }
    lines.append("END:VCALENDAR")
    return lines.map { line in
      var part = ""
      var size = 0
      for scalar in line.unicodeScalars {
        let bytes = scalar.utf8.count
        if size + bytes > 75 {
          part += "\r\n "
          size = 1
        }
        part.unicodeScalars.append(scalar)
        size += bytes
      }
      return part
    }.joined(separator: "\r\n") + "\r\n"
  }
  public static func parse(_ text: String) throws -> [Item] {
    try parse(text, zones: [:])
  }
  static func parse(_ text: String, zones: [String: EmbeddedZone]) throws -> [Item] {
    var custom = zones
    let invalid = Failure("ICS inválido o regla no admitida. No se ha importado el archivo.")
    guard text.utf8.count <= 10_000_000 else { throw invalid }
    var result: [Item] = []
    var row: Item?
    var alarm = false
    var started = false
    var ended = false
    let lines = try resolveZones(text, custom: &custom).replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(
        of: "\n ", with: ""
      ).replacingOccurrences(of: "\n\t", with: "").split(separator: "\n")
    func date(_ raw: String, _ header: String) throws -> Date {
      let zone =
        header.components(separatedBy: "TZID=").dropFirst().first?.components(separatedBy: ";")
        .first ?? TimeZone.current.identifier
      if let embedded = custom[zone], !raw.hasSuffix("Z") {
        guard let local = formatter(EmbeddedZone.utc, false).date(from: raw),
          let instant = embedded.instant(local)
        else { throw invalid }
        return instant
      }
      guard let tz = TimeZone(identifier: zone),
        let d = formatter(raw.hasSuffix("Z") ? TimeZone(secondsFromGMT: 0)! : tz, raw.count == 8)
          .date(from: raw.trimmingCharacters(in: CharacterSet(charactersIn: "Z")))
      else { throw invalid }
      return d
    }
    for line in lines {
      let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
      guard parts.count == 2 else { throw invalid }
      let header = String(parts[0])
      let v = String(parts[1])
      if line == "BEGIN:VEVENT" || line == "BEGIN:VTODO" {
        guard row == nil else { throw invalid }
        row = Item()
        row?.uid = ""
        row?.task = line == "BEGIN:VTODO"
        started = false
        ended = false
        continue
      }
      guard var item = row else { continue }
      if line == "BEGIN:VALARM" {
        guard !alarm else { throw invalid }
        alarm = true
        continue
      }
      if line == "END:VALARM" {
        guard alarm else { throw invalid }
        alarm = false
        continue
      }
      if header == "BEGIN" || (alarm && header == "END") { throw invalid }
      if alarm {
        if header == "TRIGGER", v.hasPrefix("-PT"), v.hasSuffix("M") {
          guard let offset = Int(v.dropFirst(3).dropLast()), (0...525600).contains(offset) else {
            throw invalid
          }
          if item.alert < 0 {
            row?.alert = offset
          } else {
            row?.alarms = (item.alarms ?? []) + [Alarm(.start, minutes: offset)]
          }
        } else if header == "TRIGGER;VALUE=DATE-TIME" {
          row?.alarms = (item.alarms ?? []) + [Alarm(.absolute, date: try date(v, header))]
        } else if header.hasPrefix("TRIGGER;RELATED="), v.hasSuffix("M"),
          let offset = Int(v.dropFirst(v.hasPrefix("-") ? 3 : 2).dropLast()),
          (0...525600).contains(offset)
        {
          row?.alarms =
            (item.alarms ?? []) + [
              Alarm(
                header.hasSuffix("END") ? .end : .start,
                minutes: v.hasPrefix("-") ? offset : -offset)
            ]
        }
        continue
      }
      switch header.components(separatedBy: ";")[0] {
      case "PRIORITY": item.priority = Int(v) ?? 0
      case "PERCENT-COMPLETE": item.progress = Int(v)
      case "SEQUENCE":
        guard let n = Int(v), n >= 0, n < Int32.max else { throw invalid }
        item.sequence = n
      case "COMMENT": item.comment = decode(v)
      case "ORGANIZER", "ATTENDEE":
        let role: Attendee.Role
        if header.hasPrefix("ORGANIZER") {
          role = .organizer
        } else if header.contains("CUTYPE=ROOM") {
          role = .room
        } else if header.contains("CUTYPE=RESOURCE") {
          role = .equipment
        } else if header.contains("ROLE=OPT-PARTICIPANT") {
          role = .optional
        } else {
          role = .required
        }
        let response =
          header.components(separatedBy: ";").first { $0.hasPrefix("PARTSTAT=") }.map {
            String($0.dropFirst(9))
          } ?? "NEEDS-ACTION"
        item.participants =
          (item.participants ?? []) + [
            Attendee(
              v.lowercased().hasPrefix("mailto:") ? String(v.dropFirst(7)) : v, role: role,
              response: response)
          ]
      case "UID": item.uid = decode(v)
      case "X-OWNCALENDAR-GROUP": item.group = decode(v)
      case "SUMMARY": item.title = decode(v)
      case "DESCRIPTION": item.notes = decode(v)
      case "LOCATION": item.place = decode(v)
      case "URL": item.link = decode(v)
      case "CLASS": item.confidential = v != "PUBLIC"
      case "STATUS":
        item.done = v == "COMPLETED"
        item.status = v
      case "TRANSP": item.busy = v != "TRANSPARENT"
      case "DTSTART":
        item.start = try date(v, header)
        started = true
        item.allDay = v.count == 8
        item.floating = !item.allDay && !header.contains("TZID=") && !v.hasSuffix("Z")
        if let tz = header.components(separatedBy: "TZID=").dropFirst().first {
          item.zone = tz.components(separatedBy: ";")[0]
          item.embeddedZone = custom[item.zone]
        } else if v.hasSuffix("Z") {
          item.zone = "UTC"
        }
      case "DUE", "DTEND":
        item.end = try date(v, header)
        if let tz = header.components(separatedBy: "TZID=").dropFirst().first {
          let arrival = tz.components(separatedBy: ";")[0]
          if custom[arrival] == nil {
            item.arrivalZone = arrival
          } else if arrival != item.zone {
            item.arrivalZone = "UTC"
          }
        }
        ended = true
      case "RECURRENCE-ID": item.original = try date(v, header)
      case "EXDATE":
        for part in v.split(separator: ",") { item.excluded.append(try date(String(part), header)) }
      case "RDATE":
        item.extraDates =
          (item.extraDates ?? [])
          + (try v.split(separator: ",").map { try date(String($0), header) })
      case "RRULE":
        let fields = v.components(separatedBy: ";")
        guard item.frequency == .once, fields.contains(where: { $0.hasPrefix("FREQ=") }),
          Set(fields.map { $0.components(separatedBy: "=")[0] }).count == fields.count
        else { throw invalid }
        for field in fields {
          let pair = field.components(separatedBy: "=")
          guard pair.count == 2 else { throw invalid }
          switch pair[0] {
          case "FREQ":
            guard let key = rules.first(where: { $0.value == pair[1] })?.key else { throw invalid }
            item.frequency = key
          case "INTERVAL":
            guard let n = Int(pair[1]), (1...999).contains(n) else { throw invalid }
            item.interval = n
          case "COUNT":
            guard let n = Int(pair[1]), (1...100000).contains(n) else { throw invalid }
            item.count = n
          case "UNTIL": item.until = try date(pair[1], header)
          case "BYMONTH", "BYMONTHDAY", "BYHOUR", "BYMINUTE", "BYSECOND", "BYYEARDAY":
            let tokens = pair[1].components(separatedBy: ",")
            let values = tokens.compactMap(Int.init)
            guard values.count == tokens.count, values.count <= 732 else { throw invalid }
            if item.recurrenceFilters == nil { item.recurrenceFilters = [:] }
            item.recurrenceFilters?[pair[0]] = Set(values).sorted()
          case "BYDAY":
            let tokens = pair[1].components(separatedBy: ",")
            guard tokens.count <= 366,
              tokens.allSatisfy({ token in
                guard let selector = WeekdaySelector(token) else { return false }
                return selector.ordinal == nil || fields.contains("FREQ=MONTHLY")
                  || fields.contains("FREQ=YEARLY")
              })
            else { throw invalid }
            item.byDay = tokens
          case "BYSETPOS":
            let tokens = pair[1].components(separatedBy: ",")
            let positions = tokens.compactMap(Int.init)
            guard fields.contains(where: { $0.hasPrefix("BY") && !$0.hasPrefix("BYSETPOS=") }),
              tokens.count <= 732,
              positions.count == tokens.count,
              positions.allSatisfy({ (-366...366).contains($0) && $0 != 0 })
            else { throw invalid }
            item.setPositions = positions
          case "WKST":
            guard let day = weekdays.firstIndex(of: pair[1]) else { throw invalid }
            item.weekStart = day + 1
          default: throw invalid
          }
        }
        guard item.count == 0 || item.until == nil else { throw invalid }
      case "END":
        guard !item.uid.isEmpty, v == (item.task ? "VTODO" : "VEVENT") else { throw invalid }
        if !started && !ended && item.task {
          item.undated = true
          started = true
        }
        if !started && ended && item.task {
          item.start = item.end.addingTimeInterval(-3600)
          started = true
        }
        if !ended {
          item.end =
            item.allDay
            ? item.calendar.date(byAdding: .day, value: 1, to: item.start)!
            : item.start.addingTimeInterval(3600)
        }
        guard started, item.end > item.start, item.validRecurrenceFields else { throw invalid }
        result.append(item)
        row = nil
        continue
      case "DTSTAMP", "METHOD": break
      default:
        guard (item.unmapped?.count ?? 0) < 256 else { throw invalid }
        item.unmapped = (item.unmapped ?? []) + [String(line)]
      }
      row = item
    }
    guard row == nil, !result.isEmpty else { throw invalid }
    return result
  }
  public static func merge(_ incoming: [Item], into agenda: inout Agenda) {
    for var row in incoming {
      if let old = agenda.items.first(where: { $0.uid == row.uid && $0.original == row.original }) {
        row.id = old.id
        row.group = old.group
        row.tags = old.tags
        row.details = old.details
        row.hidden = old.hidden
        row.attachments = old.attachments
        row.identity = old.identity
        row.rank = old.rank
        row.parent = old.parent
      }
      agenda.save(row)
    }
    for row in incoming {
      if let d = row.original,
        let i = agenda.items.firstIndex(where: { $0.uid == row.uid && $0.original == nil }),
        !agenda.items[i].excluded.contains(d)
      {
        agenda.items[i].excluded.append(d)
      }
    }
  }
  public static func csv(_ rows: [Item]) -> String {
    let formatter = ISO8601DateFormatter()
    return
      (["Título,Calendario,Inicio,Fin,Etiquetas"]
      + rows.map { row in
        [
          row.title, row.group, formatter.string(from: row.start), formatter.string(from: row.end),
          row.tags,
        ].map { value in
          let prefix = "=+-@".contains(value.first ?? " ") ? "'" : ""
          return "\"" + prefix + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ",")
      }).joined(separator: "\r\n")
  }
}
