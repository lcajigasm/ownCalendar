// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct RemoteChange: Codable {
  public let seq: Int
  public let object: UUID
  public let operation: UUID
  public let payload: Data?
  public init(seq: Int, object: UUID, operation: UUID, payload: Data?) {
    self.seq = seq
    self.object = object
    self.operation = operation
    self.payload = payload
  }
}
public struct ChangePage: Codable {
  public let changes: [RemoteChange]
  public let cursor: Int
  public let more: Bool
  public init(changes: [RemoteChange], cursor: Int, more: Bool) {
    self.changes = changes
    self.cursor = cursor
    self.more = more
  }
}
public struct PendingWrite: Codable, Identifiable {
  public let id: UUID
  public let operation: UUID
  public let expected: Int
  public let payload: Data?
  public var error: String?
  public var conflict: Bool
}
public struct Replica: Codable, Identifiable {
  public let id: UUID
  public let account: UUID
  public let group: String
  public var paused = false
  public var failures = 0
  public var retry = Date.distantPast
  public var last: Date?
  public var issue: String?
  public private(set) var cursor = 0
  public private(set) var pending: [UUID: PendingWrite] = [:]
  public private(set) var base: [UUID: Item] = [:]
  private var rebuilding: [UUID: Int]?
  public var rebuildingCache: Bool { rebuilding != nil }
  private var versions: [UUID: Int] = [:]
  private var sent: [UUID: PendingWrite] = [:]
  public init(id: UUID = UUID(), account: UUID, group: String) {
    self.id = id
    self.account = account
    self.group = group
  }
  public mutating func rebuild() {
    rebuilding = versions
    cursor = 0
    failures = 0
    retry = .distantPast
    issue = nil
  }
  public mutating func fail(
    _ message: String, after: TimeInterval = 0, now: Date = Date(), object: UUID? = nil
  ) {
    failures = min(12, failures + 1)
    issue = message
    if let object { pending[object]?.error = message }
    retry = now.addingTimeInterval(max(after, min(3600, 15 * pow(2, Double(failures - 1)))))
  }
  public mutating func succeeded(now: Date = Date()) {
    failures = 0
    issue = nil
    last = now
    retry = now.addingTimeInterval(300)
  }
  public mutating func stage(_ agenda: Agenda) throws {
    let local = try projection(agenda)
    for id in Set(base.keys).union(local.keys).union(pending.keys).union(sent.keys) {
      if local[id] == base[id] && sent[id] == nil {
        pending[id] = nil
        continue
      }
      if let old = pending[id], old.expected == versions[id, default: 0],
        try decode(old.payload, id) == local[id]
      {
        continue
      }
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys]
      let data = try local[id].map { try encoder.encode($0) }
      let conflict = pending[id]?.conflict ?? false
      pending[id] = PendingWrite(
        id: id, operation: UUID(), expected: versions[id, default: 0], payload: data,
        error: conflict ? "Conflicto pendiente" : nil, conflict: conflict)
    }
  }
  private func projection(_ agenda: Agenda) throws -> [UUID: Item] {
    let rows = agenda.items.filter { $0.group == group && $0.remote == nil && $0.identity == nil }
    let result = Dictionary(
      SharedRevision(items: rows).items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    guard rows.count == result.count else { throw Failure("Identificador duplicado") }
    return result
  }
  private func decode(_ data: Data?, _ id: UUID) throws -> Item? {
    guard let data else { return nil }
    var row = try JSONDecoder().decode(Item.self, from: data)
    guard row.id == id, row.remote == nil, row.identity == nil, row.details == nil,
      row.attachments == nil,
      row.start < row.end, (1...999).contains(row.interval), (0...1_000_000).contains(row.count),
      row.validRecurrenceFields, row.validEmbeddedZone,
      TimeZone(identifier: row.zone) != nil || row.customZoneName != nil
    else { throw Failure("Elemento remoto no válido") }
    guard let original = try JSONSerialization.jsonObject(with: data) as? NSDictionary,
      let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(row))
        as? NSDictionary,
      original.isEqual(encoded)
    else { throw Failure("Registro con campos sin soporte. Actualiza la aplicación.") }
    row.group = group
    return row
  }
  public mutating func prepare(_ id: UUID) throws -> PendingWrite {
    guard let write = pending[id], !write.conflict else { throw Failure("Cambio no disponible") }
    if let previous = sent[id] { return previous }
    sent[id] = write
    return write
  }
  public mutating func retryItem(_ id: UUID) {
    pending[id]?.error = nil
    retry = .distantPast
  }
  public mutating func rejected(_ id: UUID) { sent[id] = nil }
  public mutating func accept(_ page: ChangePage, into agenda: inout Agenda) throws {
    var copy = self
    var next = agenda
    try copy.apply(page, into: &next)
    self = copy
    agenda = next
  }
  private mutating func apply(_ page: ChangePage, into agenda: inout Agenda) throws {
    guard page.changes.count <= 50, !page.more || !page.changes.isEmpty else {
      throw Failure("Página inválida")
    }
    var local = try projection(agenda)
    for change in page.changes {
      let id = change.object
      guard change.seq > 0, change.seq - 1 == cursor else { throw Failure("Secuencia discontinua") }
      cursor = change.seq
      if let expected = rebuilding?[id] {
        if change.seq < expected { continue }
        guard expected == change.seq else { throw Failure("El historial del servidor ha cambiado") }
        let recovered = try decode(change.payload, id)
        rebuilding?[id] = nil
        base[id] = recovered
        if pending[id] == nil, sent[id] == nil {
          guard
            recovered == nil
              || !agenda.items.contains(where: {
                $0.id == id && ($0.group != group || $0.remote != nil || $0.identity != nil)
              })
          else {
            throw Failure("Identificador de otro calendario")
          }
          local[id] = recovered
          put(recovered, id: id, into: &agenda)
        }
        continue
      }
      if change.seq <= versions[id, default: 0] { continue }
      let incoming = try decode(change.payload, id)
      guard
        incoming == nil
          || !agenda.items.contains(where: {
            $0.id == id && ($0.group != group || $0.remote != nil || $0.identity != nil)
          })
      else { throw Failure("El identificador ya pertenece a otro calendario") }
      let mine = sent[id]?.operation == change.operation
      if let attempt = sent[id], attempt.expected < change.seq { sent[id] = nil }
      if !mine {
        let merged = try Reconciliation(
          base: base[id].map { [$0] } ?? [], local: local[id].map { [$0] } ?? [],
          incoming: incoming.map { [$0] } ?? [])
        if !merged.conflicts.isEmpty || pending[id]?.conflict == true {
          try stage(agenda)
          pending[id]?.conflict = true
          pending[id]?.error = "Conflicto pendiente"
        } else {
          local[id] = merged.items.first
          put(local[id], id: id, into: &agenda)
        }
      }
      base[id] = incoming
      versions[id] = change.seq
    }
    if !page.more, let rebuilding {
      guard rebuilding.isEmpty else {
        throw Failure("Historial incompleto. La cola se conserva sin enviar.")
      }
      self.rebuilding = nil
    }
    guard page.cursor == cursor else { throw Failure("Cursor no válido") }
    try stage(agenda)
  }
  private func put(_ row: Item?, id: UUID, into agenda: inout Agenda) {
    guard var row else {
      agenda.items.removeAll {
        $0.id == id && $0.group == group && $0.remote == nil && $0.identity == nil
      }
      return
    }
    if let old = agenda.items.first(where: { $0.id == id }) {
      row.details = old.details
      row.hidden = old.hidden
      row.attachments = old.attachments
      row.unmapped = old.unmapped
    }
    agenda.save(row)
  }
  public mutating func resolve(_ id: UUID, keepLocal: Bool, copy: Bool, agenda: inout Agenda) throws
  {
    guard pending[id]?.conflict == true else { throw Failure("Conflicto ya resuelto") }
    if copy, var other = keepLocal ? base[id] : agenda.items.first(where: { $0.id == id }) {
      other.id = UUID()
      other.uid = UUID().uuidString
      other.original = nil
      other.title += " (copia)"
      agenda.save(other)
    }
    if !keepLocal { put(base[id], id: id, into: &agenda) }
    pending[id] = nil
    try stage(agenda)
  }
}
