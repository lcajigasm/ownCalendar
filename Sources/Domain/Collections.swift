import Foundation

public struct CollectionInfo: Identifiable, Equatable {
  public let name: String, origin: String
  public let writable: Bool
  public let updated: Date?
  public var id: String { origin + "/" + name }
  public init(_ name: String, origin: String, writable: Bool, updated: Date? = nil) {
    self.name = name
    self.origin = origin
    self.writable = writable
    self.updated = updated
  }
}
public protocol CalendarAdapter {
  var collections: [CollectionInfo] { get }
  func read(_ range: Range<Date>) -> [Item]
  mutating func write(_ item: Item) throws
  mutating func remove(_ item: Item) throws
}
extension Agenda: CalendarAdapter {
  public var localGroups: [String] {
    Set(items.map(\.group) + Array((colors ?? [:]).keys) + ["Personal", "Entrada"]).sorted()
  }
  public var collections: [CollectionInfo] {
    localGroups.map { CollectionInfo($0, origin: "Local", writable: true) }
  }
  public func read(_ range: Range<Date>) -> [Item] { rows(range) }
  public mutating func write(_ item: Item) throws {
    guard item.remote == nil else { throw Failure("Solo lectura") }
    save(item)
  }
  public mutating func remove(_ item: Item) throws {
    guard item.remote == nil else { throw Failure("Solo lectura") }
    replace(item, with: nil, single: false)
  }
  public mutating func rename(_ name: String, to target: String, color: String) throws {
    guard !target.isEmpty, target == name || !localGroups.contains(target) else {
      throw Failure("Nombre ocupado o vacío")
    }
    if colors == nil { colors = [:] }
    colors?[name] = nil
    colors?[target] = color
    for i in items.indices where items[i].group == name { items[i].group = target }
    for i in templates.indices where templates[i].group == name { templates[i].group = target }
    calendarSets = calendarSets?.map { value in
      var set = value
      if set.groups.remove(name) != nil { set.groups.insert(target) }
      if set.eventGroup == name { set.eventGroup = target }
      if set.taskGroup == name { set.taskGroup = target }
      return set
    }
    if eventGroup == name { eventGroup = target }
    if taskGroup == name { taskGroup = target }
    mirrors = mirrors?.map { rule in
      var copy = rule
      if rule.source == name { copy.source = target }
      if rule.destination == name { copy.destination = target }
      return copy
    }
    if var policy {
      for type in ["evento", "tarea", "día", "aniversario"] {
        let key = name + "/" + type
        if let minutes = policy.defaults.removeValue(forKey: key) {
          policy.defaults[target + "/" + type] = minutes
        }
      }
      self.policy = policy
    }
  }
  public mutating func deleteGroup(_ group: String) {
    calendarSets = calendarSets?.compactMap { value in
      var set = value
      set.groups.remove(group)
      if set.eventGroup == group { set.eventGroup = nil }
      if set.taskGroup == group { set.taskGroup = nil }
      return set.groups.isEmpty ? nil : set
    }
    items.removeAll { $0.group == group }
    templates.removeAll { $0.group == group }
    colors?[group] = nil
    mirrors?.removeAll { $0.source == group || $0.destination == group }
    if taskGroup == group { taskGroup = nil }
    if eventGroup == group { eventGroup = nil }
  }
}
