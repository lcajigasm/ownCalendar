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
    revision = modified?.description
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
