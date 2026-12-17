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

/// Credentials live only in the owning process. A failed login never replaces another account.
public struct AccountBook<Client, Snapshot> {
  public struct Entry: Identifiable {
    public let id: [String]
    public let label: String
    public let client: Client
    public let snapshot: Snapshot
    public let source: ReadOnlySource
    public var visible: Bool
  }
  public private(set) var entries: [Entry] = []
  public var selection: [String]?
  public init() {}
  public var current: Entry? { entries.first { $0.id == selection } }
  public var sources: [ReadOnlySource] { entries.filter(\.visible).map(\.source) }

  public mutating func save(
    id: [String], label: String, client: Client, snapshot: Snapshot,
    items: [Item], origin: String
  ) {
    let index = entries.firstIndex { $0.id == id }
    let rows = items.map { item in
      var copy = item
      copy.group += " · " + label
      return copy
    }
    let entry = Entry(
      id: id, label: label, client: client, snapshot: snapshot,
      source: ReadOnlySource(rows, origin: origin, updated: Date()),
      visible: index.map { entries[$0].visible } ?? true)
    if let index { entries[index] = entry } else { entries.append(entry) }
    selection = id
  }
  public mutating func show(_ visible: Bool) {
    if let index = entries.firstIndex(where: { $0.id == selection }) {
      entries[index].visible = visible
    }
  }
  public mutating func disconnect() {
    let target = selection
    entries.removeAll { $0.id == target }
    selection = entries.first?.id
  }
}
