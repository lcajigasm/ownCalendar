// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct ImportPreview {
  public let suggestedDestination: String
  public let accepted: [Item]
  public let rejected: [Int]
  public let unsupported: Set<String>
  public init(_ contents: String) throws {
    guard contents.utf8.count <= 10_000_000 else { throw Failure("Archivo superior a 10 MB") }
    var buffer: [String] = []
    var items: [Item] = []
    var errors: [Int] = []
    var number = 0
    var unknown = Set<String>()
    var zones: [String: EmbeddedZone] = [:]
    let lines = try Exchange.resolveZones(contents, custom: &zones).replacingOccurrences(
      of: "\r\n", with: "\n"
    )
    .split(separator: "\n")
    for line in lines {
      if line == "BEGIN:VEVENT" || line == "BEGIN:VTODO" {
        if !buffer.isEmpty { errors.append(number) }
        number += 1
        guard number <= 50000 else { throw Failure("Demasiados elementos") }
        buffer = [String(line)]
      } else if !buffer.isEmpty {
        buffer.append(String(line))
        if line == "END:VEVENT" || line == "END:VTODO" {
          do {
            let rows = try Exchange.parse(buffer.joined(separator: "\r\n"), zones: zones)
            for item in rows {
              for field in item.unmapped ?? [] {
                unknown.insert(String(field.prefix { $0 != ":" && $0 != ";" }))
              }
            }
            items += rows
          } catch { errors.append(number) }
          buffer = []
        }
      }
    }
    if !buffer.isEmpty { errors.append(number) }
    guard !items.isEmpty else {
      throw Failure("No hay elementos compatibles. Rechazados: \(errors.count)")
    }
    let destinations = Set(items.map(\.group))
    if lines.filter({ $0.hasPrefix("X-OWNCALENDAR-GROUP:") }).count == items.count,
      destinations.count == 1, let group = destinations.first, !group.isEmpty,
      group.count <= 200, !group.contains(where: { $0.isNewline })
    {
      suggestedDestination = group
    } else {
      suggestedDestination = "Importados"
    }
    accepted = items
    rejected = errors
    unsupported = unknown
  }
  public func simulate(in agenda: Agenda, destination: String) -> (Agenda, [String]) {
    var next = agenda
    var report: [String] = []
    let incoming = accepted.map { value in
      var row = value
      row.group = destination
      let old = agenda.items.first { $0.uid == row.uid && $0.original == row.original }
      report.append(
        (old == nil ? "Añadir" : "Actualizar") + " · " + (old?.group ?? destination) + " · "
          + row.title)
      return row
    }
    Exchange.merge(incoming, into: &next)
    report += rejected.map { "Omitir · elemento \($0)" }
    return (next, report)
  }
}

extension Item {
  public func displayed(in zone: TimeZone) -> Item {
    guard floating == true || allDay, zone.identifier != self.zone else { return self }
    var c = calendar
    c.timeZone = zone
    func convert(_ d: Date) -> Date {
      c.date(
        from: calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)) ?? d
    }
    var copy = self
    copy.start = convert(start)
    copy.end = convert(end)
    copy.original = original.map(convert)
    copy.excluded = excluded.map(convert)
    copy.extraDates = extraDates?.map(convert)
    copy.until = until.map(convert)
    copy.zone = zone.identifier
    return copy
  }
  public var standalone: Item {
    var row = self
    row.uid = occurrenceID.uuidString
    row.original = nil
    row.excluded = []
    row.extraDates = nil
    row.frequency = .once
    row.lastWeekday = nil
    row.byDay = nil
    row.setPositions = nil
    row.recurrenceFilters = nil
    row.weekStart = nil
    return row
  }
}
