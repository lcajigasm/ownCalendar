// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct ReadOnlySource: CalendarAdapter {
  public let collections: [CollectionInfo]
  public let items: [Item]
  public init(_ items: [Item], origin: String, updated: Date?) {
    self.items = items
    collections = Set(items.map(\.group)).sorted().map {
      CollectionInfo($0, origin: origin, writable: false, updated: updated)
    }
  }
  public func read(_ range: Range<Date>) -> [Item] {
    items.flatMap { $0.displayed(in: .current).occurrences(range) }
  }
  /// Re-resolve a selected occurrence against the current read-only snapshot.
  public func resolve(_ selection: Item, zone: TimeZone = .current) -> Item? {
    guard selection.identity != nil, let row = items.first(where: { $0.id == selection.id })
    else { return nil }
    let display = row.displayed(in: zone)
    if display.frequency == .once && display.extraDates?.isEmpty != false {
      return display.excluded.contains(display.start) ? nil : display
    }
    let instant = selection.start
    return display.occurrences(instant..<instant.addingTimeInterval(1)).first {
      $0.start == instant
    }
  }
  public func write(_ item: Item) throws { throw Failure("Edición no permitida en este origen") }
  public func remove(_ item: Item) throws {
    throw Failure("Eliminación no permitida en este origen")
  }
}
