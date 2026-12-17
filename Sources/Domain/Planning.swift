// SPDX-License-Identifier: MPL-2.0
import CryptoKit
import Foundation

public struct RemoteKey: Codable, Equatable {
  public var provider: String, account: String, collection: String, record: String
  public var revision: String?
  public init(
    _ provider: String, _ account: String, _ collection: String, _ record: String,
    revision: String? = nil
  ) {
    self.provider = provider
    self.account = account
    self.collection = collection
    self.record = record
    self.revision = revision
  }
  public func identifier(original: Date?) -> UUID {
    let values = [
      provider, account, collection, record,
      original.map { String($0.timeIntervalSince1970) } ?? "",
    ]
    let hash = SHA256.hash(data: Data(values.map { "\($0.utf8.count):" + $0 }.joined().utf8))
    return UUID(uuid: hash.withUnsafeBytes { $0.loadUnaligned(as: uuid_t.self) })
  }
}
extension UUID {
  fileprivate static func derived(_ values: [String]) -> UUID {
    let digest = SHA256.hash(data: Data(values.joined(separator: "|").utf8))
    return UUID(uuid: digest.withUnsafeBytes { $0.loadUnaligned(as: uuid_t.self) })
  }
}
public struct Attendee: Codable, Equatable {
  public enum Role: String, Codable { case organizer, required, optional, room, equipment }
  public var address: String, role: Role, response: String
  public init(_ address: String, role: Role, response: String = "pending") {
    self.address = address
    self.role = role
    self.response = response
  }
}
public struct Attachment: Codable, Equatable, Identifiable {
  public enum Content: Codable, Equatable {
    case copy(Data)
    case reference(Data)
    case remote(URL)
  }
  public var id = UUID()
  public var name: String, content: Content
  public init(_ name: String, _ content: Content) {
    self.name = name
    self.content = content
  }
}
public struct LocalDetails: Codable, Equatable {
  public var videoAccount: UUID?
  public var videoTitle: String?
  public var route: RoutePlan?
  public var departureMargin: Int?
  public var contactIDs: [String]?
  public var annotation = "", color = "", icon = "", graphic = ""
  public var sticky = false, daily = false
  public init() {}
}
public struct Alarm: Codable, Equatable, Identifiable {
  public var id = UUID()
  public enum Anchor: String, Codable, CaseIterable {
    case start = "Inicio"
    case end = "Fin"
    case absolute = "Fecha fija"
  }
  public var anchor: Anchor
  public var minutes: Int
  public var date: Date
  public init(_ anchor: Anchor, minutes: Int = 0, date: Date = Date()) {
    self.anchor = anchor
    self.minutes = minutes
    self.date = date
  }
  public func trigger(_ item: Item) -> Date {
    switch anchor {
    case .absolute: return date
    case .start: return item.start.addingTimeInterval(-Double(minutes) * 60)
    case .end: return item.end.addingTimeInterval(-Double(minutes) * 60)
    }
  }
}
public struct Mirror: Codable, Equatable, Identifiable {
  public var id = UUID()
  public var source = "", destination = "", query = ""
  public var origin: UUID?
  public var padding = 0
  public var title = false, location = false
  public init() {}
  public func block(_ sourceItem: Item) -> Item? {
    guard source != destination, !destination.isEmpty, sourceItem.remote == nil,
      sourceItem.group == source, sourceItem.busy, !sourceItem.task, sourceItem.matches(query),
      origin == nil || origin == sourceItem.id
    else { return nil }
    let seconds = TimeInterval(padding) * 60
    var result = Item(
      title && !sourceItem.confidential ? sourceItem.title : "Ocupado", at: sourceItem.start)
    result.start = sourceItem.start.addingTimeInterval(-seconds)
    result.end = sourceItem.end.addingTimeInterval(seconds)
    result.id = .derived([id.uuidString, sourceItem.key])
    result.uid = result.id.uuidString
    result.group = destination
    result.remote = "mirror/" + id.uuidString + "/" + sourceItem.id.uuidString
    result.allDay = sourceItem.allDay && padding == 0
    if location && !sourceItem.confidential { result.place = sourceItem.place }
    return result
  }
}
extension Item {
  public mutating func identify(_ key: RemoteKey, original: Date?) {
    identity = key
    remote = key.record
    id = key.identifier(original: original)
  }
  public var occurrenceID: UUID {
    if let identity { return identity.identifier(original: original) }
    return .derived([uid, String((original ?? start).timeIntervalSince1970)])
  }
  public var local: LocalDetails {
    get { details ?? LocalDetails() }
    set { details = newValue }
  }
}
extension Agenda {
  public mutating func split(_ occurrence: Item, future: Item?) throws {
    guard let index = items.firstIndex(where: { $0.id == occurrence.id }),
      items[index].frequency != .once
    else { throw Failure("Serie no disponible") }
    let base = items[index]
    let pivot = occurrence.start
    guard pivot > base.start else {
      replace(base, with: future, single: false)
      return
    }
    var rule = base
    rule.excluded = []
    rule.extraDates = nil
    let elapsed = rule.occurrences(base.start..<pivot).count
    guard elapsed > 0 else { throw Failure("Fecha fuera de la serie") }
    items[index].until = pivot.addingTimeInterval(-1)
    items[index].count = 0
    items[index].excluded = base.excluded.filter { $0 < pivot }
    items[index].extraDates = base.extraDates?.filter { $0 < pivot }
    guard var next = future else {
      items.removeAll { $0.uid == base.uid && ($0.original ?? .distantPast) >= pivot }
      return
    }
    next.id = UUID()
    next.uid = UUID().uuidString
    let offset = next.start.timeIntervalSince(pivot)
    if next.count == base.count && base.count > 0 { next.count = max(1, base.count - elapsed) }
    if next.until == base.until { next.until = base.until?.addingTimeInterval(offset) }
    next.excluded = base.excluded.filter { $0 >= pivot }.map { $0.addingTimeInterval(offset) }
    next.extraDates = base.extraDates?.filter { $0 >= pivot }.map { $0.addingTimeInterval(offset) }
    for i in items.indices
    where items[i].uid == base.uid && (items[i].original ?? .distantPast) >= pivot {
      items[i].uid = next.uid
      items[i].original = items[i].original?.addingTimeInterval(offset)
    }
    save(next)
  }
}
