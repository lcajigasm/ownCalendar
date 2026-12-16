import Foundation

public struct Difference: Identifiable, Equatable {
  public let id: UUID
  public let local: Item?
  public let incoming: Item?
  public let fields: [String]
}
public struct Reconciliation {
  public var items: [Item] = []
  public var conflicts: [Difference] = []
  public init(base: [Item], local: [Item], incoming: [Item]) throws {
    func map(_ items: [Item]) throws -> [UUID: Item] {
      let result = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
      guard result.count == items.count else { throw Failure("Identidad repetida en la colección") }
      return result
    }
    let before = try map(base)
    let here = try map(local)
    let there = try map(incoming)
    for id in Set(before.keys).union(here.keys).union(there.keys).sorted(by: {
      $0.uuidString < $1.uuidString
    }) {
      let a = before[id]
      let b = here[id]
      let c = there[id]
      if b == c || c == a {
        if let b { items.append(b) }
        continue
      }
      if b == a {
        if let c { items.append(c) }
        continue
      }
      guard let a, let b, let c else {
        conflicts.append(
          Difference(id: id, local: b, incoming: c, fields: ["Alta o eliminación concurrente"]))
        continue
      }
      func dictionary(_ row: Item) throws -> [String: Any] {
        guard
          let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(row))
            as? [String: Any]
        else { throw Failure("Registro no válido") }
        return value
      }
      let old = try dictionary(a)
      let left = try dictionary(b)
      let right = try dictionary(c)
      var merged = left
      var issues = [String]()
      func equal(_ x: Any?, _ y: Any?) -> Bool {
        (x as? NSObject ?? NSNull()).isEqual(y as? NSObject ?? NSNull())
      }
      for field in Set(old.keys).union(left.keys).union(right.keys) {
        if equal(left[field], right[field]) || equal(old[field], right[field]) { continue }
        if equal(old[field], left[field]) || field == "identity" {
          merged[field] = right[field]
        } else {
          issues.append(field)
        }
      }
      let row = try JSONDecoder().decode(
        Item.self, from: JSONSerialization.data(withJSONObject: merged))
      if row.end <= row.start { issues.append("Intervalo no válido") }
      if issues.isEmpty {
        items.append(row)
      } else {
        conflicts.append(Difference(id: id, local: b, incoming: c, fields: issues.sorted()))
      }
    }
  }
  public mutating func resolve(_ diff: Difference, keepLocal: Bool, copy: Bool) {
    guard conflicts.contains(diff) else { return }
    if let selected = keepLocal ? diff.local : diff.incoming { items.append(selected) }
    if copy, var other = keepLocal ? diff.incoming : diff.local {
      other.id = UUID()
      other.uid = UUID().uuidString
      other.original = nil
      other.identity = nil
      other.remote = nil
      other.title += " (copia)"
      items.append(other)
    }
    conflicts.removeAll { $0.id == diff.id }
  }
}
public struct SharedRevision: Codable, Equatable {
  public let version: Int
  public let token: UUID
  public let items: [Item]
  public init(items: [Item]) {
    version = 1
    token = UUID()
    self.items = items.map { item in
      var row = item
      row.attachments = nil
      row.details = nil
      row.hidden = false
      row.identity = nil
      row.remote = nil
      row.unmapped = nil
      return row
    }
  }
  public static func read(from file: URL) throws -> SharedRevision? {
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    let data = try Data(contentsOf: file)
    let revision = try JSONDecoder().decode(Self.self, from: data)
    guard revision.version == 1, revision.items.count <= 100000,
      revision.items.allSatisfy({
        $0.start < $0.end && $0.remote == nil && $0.identity == nil && $0.attachments == nil
          && (1...999).contains($0.interval)
      })
    else { throw Failure("Revisión incorrecta") }
    return revision
  }
  public func publish(to file: URL, expected: UUID?) throws {
    let coordinator = NSFileCoordinator()
    var problem: NSError?
    var outcome: Error?
    coordinator.coordinate(writingItemAt: file, options: .forReplacing, error: &problem) { target in
      do {
        let latest = try Self.read(from: target)
        if latest?.token == token { return }
        guard latest?.token == expected else {
          throw Failure("Revisión modificada. Actualiza antes de publicar.")
        }
        try JSONEncoder().encode(self).write(to: target, options: .atomic)
      } catch { outcome = error }
    }
    if let problem { throw problem }
    if let outcome { throw outcome }
  }
}
