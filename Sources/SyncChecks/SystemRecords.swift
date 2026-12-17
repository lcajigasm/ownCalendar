// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Providers

func verifySystemRecords() throws {
  let start = Date(timeIntervalSince1970: 1_767_225_600)
  func record(_ source: String, modified: Date? = nil) -> SystemRecord {
    SystemRecord(
      source: source, collection: "work", record: "42", group: "Demo · Test",
      title: "Test", externalID: "uid", modified: modified)
  }
  func event(_ source: SystemRecord, _ occurrence: Date) -> Item {
    source.event(
      start: start, end: start.addingTimeInterval(86400), occurrence: occurrence,
      guests: ["Alice"], allDay: true, notes: "Notes", url: URL(string: "https://example.org"),
      location: "Office", free: true)
  }
  let first = event(record("A"), start)
  let changed = event(record("A", modified: start), start)
  guard first.id == changed.id, first.identity?.revision != changed.identity?.revision,
    first.id != event(record("B"), start).id,
    first.id != event(record("A"), start.addingTimeInterval(86400)).id,
    first.id == first.occurrenceID, first.uid == "uid", first.remote == "42",
    first.guests == ["Alice"], first.allDay, !first.busy,
    first.end == start.addingTimeInterval(86400),
    first.group == "Demo · Test", first.place == "Office", first.link == "https://example.org",
    first.notes == "Notes"
  else { throw Failure("Identidad o campos EventKit") }
  let due = DateComponents(
    calendar: Calendar(identifier: .gregorian),
    timeZone: TimeZone(identifier: "Europe/Madrid"), year: 2026, month: 1, day: 1, hour: 1)
  guard let task = record("A").reminder(due: due), task.task, task.start == start,
    task.zone == "Europe/Madrid", task.identity?.provider == "Reminders",
    task.id != first.id, record("A").reminder(due: nil) == nil
  else { throw Failure("Vencimiento de Recordatorios") }
  var series = first
  series.frequency = .weekly
  let zone = series.calendar.timeZone
  let second = series.calendar.date(byAdding: .day, value: 7, to: series.start)!
  let selected = series.moved(to: second)
  func resolve(_ row: Item) -> Item? {
    ReadOnlySource([row], origin: "Test", updated: start).resolve(selected, zone: zone)
  }
  series.title = "Revised"
  guard resolve(series)?.title == "Revised", resolve(series)?.start == second,
    resolve(event(record("B"), start)) == nil
  else { throw Failure("La selección no conserva la aparición o la cuenta") }
  series.excluded = [second]
  guard resolve(series) == nil else { throw Failure("Se conserva una aparición eliminada") }
  print("EventKit y Recordatorios · proyecciones sintéticas OK")
}
