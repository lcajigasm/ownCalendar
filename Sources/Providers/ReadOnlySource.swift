import Domain
import Foundation

public struct ReadOnlySource: CalendarAdapter {
  public let collections: [CollectionInfo]
  let items: [Item]
  public init(_ items: [Item], origin: String, updated: Date?) {
    self.items = items
    collections = Set(items.map(\.group)).sorted().map {
      CollectionInfo($0, origin: origin, writable: false, updated: updated)
    }
  }
  public func read(_ range: Range<Date>) -> [Item] {
    items.flatMap { $0.displayed(in: .current).occurrences(range) }
  }
  public func write(_ item: Item) throws { throw Failure("Edición no permitida en este origen") }
  public func remove(_ item: Item) throws {
    throw Failure("Eliminación no permitida en este origen")
  }
}
