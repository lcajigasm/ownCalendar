// SPDX-License-Identifier: MPL-2.0
import Foundation

public enum FamilySchedule {
  public static func parse(_ data: Data, now: Date = Date()) throws -> [Item] {
    guard let raw = String(data: data, encoding: .utf8), raw.contains("BEGIN:VCALENDAR"),
      raw.contains("END:VCALENDAR")
    else { throw Failure("Calendario ICS no válido.") }
    guard raw.contains("BEGIN:VEVENT") else { return [] }
    let preview = try ImportPreview(raw)
    guard preview.rejected.isEmpty, preview.accepted.count <= 2500 else {
      throw Failure("Hay citas incompatibles o más de 2500 elementos.")
    }
    var agenda = Agenda()
    Exchange.merge(preview.accepted, into: &agenda)
    let privateSeries = Set(
      agenda.items.filter { $0.original == nil && $0.confidential }.map(\.uid))
    let today = Calendar.current.startOfDay(for: now)
    let end = Calendar.current.date(byAdding: .day, value: 14, to: today)!
    return agenda.items.filter { !$0.task && $0.status != "CANCELLED" }.flatMap {
      var event = $0
      if privateSeries.contains(event.uid) { event.confidential = true }
      if event.confidential { event.title = "Ocupado" }
      event.notes = ""
      event.place = ""
      event.guests = nil
      event.participants = nil
      event.link = ""
      return event.displayed(in: .current).occurrences(today..<end)
    }.sorted { $0.start < $1.start }
  }

  public static func title(_ item: Item, reveal: Bool) -> String {
    reveal && !item.confidential ? item.title : "Ocupado"
  }
}
