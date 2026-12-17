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
  let other = event(record("B"), start)
  let next = event(record("A"), start.addingTimeInterval(86400))
  guard try SystemWrite.target(first, in: [other, next, first]) == 2 else {
    throw Failure("Destino incorrecto")
  }
  var edited = first
  edited.notes = "remote edit"
  for candidates in [[], [other], [next], [changed], [first, first], [edited]] {
    if (try? SystemWrite.target(first, in: candidates)) != nil {
      throw Failure("Escritura obsoleta o ambigua")
    }
  }
  guard (try? SystemWrite.target(task, in: [task])) == nil else {
    throw Failure("Escritura de recordatorio")
  }
  try SystemWrite.validate(first)
  var invalid = first
  invalid.end = first.start
  guard (try? SystemWrite.validate(invalid)) == nil else { throw Failure("Duración inválida") }
  invalid = first
  invalid.title = "  "
  guard (try? SystemWrite.validate(invalid)) == nil else { throw Failure("Título vacío") }
  var source = Item("Solo esta aparición", at: start)
  source.frequency = .monthly
  source.notes = "Detalles"
  source.guests = ["Invitado"]
  source.link = "https://example.org"
  guard let copy = SystemWrite.copyOfLocalOccurrence(source), copy.id != source.id,
    copy.uid != source.uid, copy.guests == nil, copy.notes == source.notes,
    copy.link.isEmpty, copy.frequency == .once,
    SystemWrite.copyOfLocalOccurrence(first) == nil,
    (try? SystemWrite.validate(source)) == nil
  else { throw Failure("Copia o repetición de cita local") }
  source.count = 4
  try SystemWrite.validate(source)
  source.confidential = true
  guard SystemWrite.copyOfLocalOccurrence(source) == nil else {
    throw Failure("Copia de cita confidencial")
  }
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
  var family = Item("Excursión", at: start)
  family.frequency = .daily
  family.count = 3
  family.excluded = [start.addingTimeInterval(86400)]
  family.confidential = true
  let schedule = try FamilySchedule.parse(Data(Exchange.ics([family]).utf8), now: start)
  guard schedule.count == 2,
    schedule.allSatisfy({ FamilySchedule.title($0, reveal: true) == "Ocupado" }),
    FamilySchedule.title(first, reveal: false) == "Ocupado",
    FamilySchedule.title(first, reveal: true) == first.title,
    (try? FamilySchedule.parse(Data("not a calendar".utf8))) == nil
  else { throw Failure("Privacidad o recurrencia de la agenda familiar") }
  var exception = Item("Título oculto", at: second)
  exception.uid = family.uid
  exception.original = second
  exception.notes = "Privado"
  let protected = try FamilySchedule.parse(
    Data(Exchange.ics([family, exception]).utf8), now: start)
  guard protected.contains(where: { $0.original == second }),
    protected.allSatisfy({ $0.title == "Ocupado" && $0.notes.isEmpty })
  else {
    throw Failure("La excepción de la serie debe conservar la privacidad")
  }
  print("Agenda familiar · privacidad y recurrencia OK")
  print("EventKit y Recordatorios · proyecciones sintéticas OK")
}
