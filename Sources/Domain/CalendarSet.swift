// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct CalendarSet: Codable, Equatable, Identifiable {
  public let id: UUID
  public var name: String
  public var groups: Set<String>
  public var view: String
  public var filter: String
  public var tasksOnly: Bool
  public var eventGroup: String?
  public var taskGroup: String?
  public var shortcut: Int?
  public var location: SetLocation?
  public init(
    name: String, groups: Set<String>, view: String, filter: String = "", tasksOnly: Bool = false,
    eventGroup: String? = nil, taskGroup: String? = nil, shortcut: Int? = nil
  ) {
    id = UUID()
    self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    self.groups = groups
    self.view = view
    self.filter = filter
    self.tasksOnly = tasksOnly
    self.eventGroup = eventGroup
    self.taskGroup = taskGroup
    self.shortcut = shortcut
  }
  public func includes(_ item: Item) -> Bool {
    guard groups.contains(item.group), !tasksOnly || item.task else { return false }
    if filter.isEmpty { return true }
    guard !item.confidential, !filter.hasPrefix("fts:") else { return false }
    return item.search(filter)
  }
}
extension Agenda {
  public mutating func saveSet(_ value: CalendarSet) throws {
    var sets = calendarSets ?? []
    sets.removeAll { $0.id == value.id }
    guard !value.name.isEmpty, value.name.count <= 64, !value.groups.isEmpty,
      !sets.contains(where: { $0.name.localizedCaseInsensitiveCompare(value.name) == .orderedSame }
      ),
      [value.eventGroup, value.taskGroup].compactMap({ $0 }).allSatisfy(value.groups.contains)
    else { throw Failure("Revisa el nombre, los calendarios visibles y los destinos") }
    if let key = value.shortcut {
      guard (1...9).contains(key), !sets.contains(where: { $0.shortcut == key }) else {
        throw Failure("Atajo ocupado o no válido")
      }
    }
    sets.append(value)
    calendarSets = sets
  }
}

public struct SetLocation: Codable, Equatable {
  public var latitude: Double, longitude: Double, radius: Double
  public var priority: Int
  public init(latitude: Double, longitude: Double, radius: Double, priority: Int) {
    self.latitude = latitude
    self.longitude = longitude
    self.radius = radius
    self.priority = priority
  }
  public func contains(latitude lat: Double, longitude lon: Double, accuracy: Double) -> Bool {
    guard accuracy >= 0, (-90...90).contains(lat), (-180...180).contains(lon) else { return false }
    let radians = Double.pi / 180
    let a =
      pow(sin((lat - latitude) * radians / 2), 2) + cos(latitude * radians) * cos(lat * radians)
      * pow(sin((lon - longitude) * radians / 2), 2)
    return 12_742_000 * asin(sqrt(min(1, max(0, a)))) + accuracy <= radius
  }
}
public struct TagRule: Codable, Equatable, Identifiable {
  public let id: UUID
  public let query: String, tag: String
  public init(query: String, tag: String) throws {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let value = tag.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !term.isEmpty, !value.isEmpty, !value.contains(","), !term.hasPrefix("fts:") else {
      throw Failure("Indica un filtro y una etiqueta sin comas")
    }
    id = UUID()
    self.query = term
    self.tag = value
  }
  public func applies(to item: Item) -> Bool {
    item.remote == nil && item.identity == nil && item.search(query)
      && !item.tags.split(separator: ",").contains {
        $0.trimmingCharacters(in: .whitespaces).localizedCaseInsensitiveCompare(tag) == .orderedSame
      }
  }
}
extension Agenda {
  public func automaticSet(latitude: Double, longitude: Double, accuracy: Double) -> CalendarSet? {
    (calendarSets ?? []).filter {
      $0.location?.contains(latitude: latitude, longitude: longitude, accuracy: accuracy) == true
    }.sorted { lhs, rhs in
      let a = lhs.location?.priority ?? 0
      let b = rhs.location?.priority ?? 0
      return a == b ? lhs.id.uuidString < rhs.id.uuidString : a > b
    }.first
  }
  public func tagged(_ item: Item) -> Item {
    var result = item
    for rule in tagRules ?? [] where rule.applies(to: item) {
      if !result.tags.split(separator: ",").contains(where: {
        $0.trimmingCharacters(in: .whitespaces).localizedCaseInsensitiveCompare(rule.tag)
          == .orderedSame
      }) {
        result.tags += (result.tags.isEmpty ? "" : ",") + rule.tag
      }
    }
    return result
  }
}
