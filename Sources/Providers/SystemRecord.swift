// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

/// Snapshot taken before leaving the EventKit callback.
public struct SystemRecord {
  let source: String, collection: String, record: String, group: String, title: String
  let uid: String, revision: String?
  public init(
    source: String, collection: String, record: String, group: String, title: String?,
    externalID: String?, modified: Date?
  ) {
    self.source = source
    self.collection = collection
    self.record = record
    self.group = group
    self.title = title ?? ""
    uid = externalID ?? record
    revision = modified.map { String($0.timeIntervalSinceReferenceDate) }
  }
  private func item(_ provider: String, at start: Date, original: Date?) -> Item {
    var row = Item(title, at: start)
    row.uid = uid
    row.original = original
    row.group = group
    row.identify(
      RemoteKey(provider, source, collection, record, revision: revision), original: original)
    return row
  }
  public func event(
    start: Date, end: Date, occurrence: Date?, guests: [String]?, allDay: Bool,
    notes: String?, url: URL?, location: String?, free: Bool
  ) -> Item {
    var row = item("EventKit", at: start, original: occurrence)
    row.start = start
    row.guests = guests
    row.end = end
    row.allDay = allDay
    row.notes = notes ?? ""
    row.link = url?.absoluteString ?? ""
    row.place = location ?? ""
    row.busy = !free
    return row
  }
  public func reminder(due: DateComponents?) -> Item? {
    guard let due, let date = (due.calendar ?? Calendar.current).date(from: due) else { return nil }
    var row = item("Reminders", at: date, original: nil)
    row.task = true
    if let zone = due.timeZone { row.zone = zone.identifier }
    return row
  }
}

/// Resolve a write only against a fresh snapshot of the exact occurrence the user opened.
public enum SystemWrite {
  public static func target(_ original: Item, in candidates: [Item]) throws -> Int {
    guard let key = original.identity, key.provider == "EventKit", !original.task else {
      throw Failure("Esta cita no pertenece a Calendario.")
    }
    let indices = candidates.indices.filter { candidates[$0].id == original.id }
    guard indices.count == 1, let index = indices.first, candidates[index] == original else {
      throw Failure("La cita cambió o ya no existe. Cierra el editor y vuelve a abrirla.")
    }
    return index
  }

  /// Copy only fields the destination editor displays before the user commits.
  public static func copyOfLocalOccurrence(_ source: Item) -> Item? {
    guard !source.task, !source.confidential, source.identity == nil, source.remote == nil
    else { return nil }
    var row = Item(source.title, at: source.start)
    row.start = source.start
    row.end = source.end
    row.allDay = source.allDay
    row.place = source.place
    row.notes = source.notes
    return row
  }

  public static func validate(_ row: Item) throws {
    guard
      row.frequency == .once || ((1...99).contains(row.interval) && (2...999).contains(row.count))
    else { throw Failure("Elige entre 2 y 999 apariciones.") }
    guard !row.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      row.end > row.start, !row.task
    else {
      throw Failure("Escribe un título y elige un final posterior al inicio.")
    }
  }
}
