// SPDX-License-Identifier: MPL-2.0
import CryptoKit
import Domain
import Foundation

/// A manually synchronized profile, separate from calendar publication and provider credentials.
public struct PrivateProfile: Codable, Equatable {
  private struct Metadata: Codable, Equatable {
    let details: LocalDetails?
    let hidden: Bool
  }
  public let revision: UUID
  private let version: Int
  private let preferences: Preferences?
  private let colors: [String: String]?
  private let templates: [Item]
  private let filters: [String: String]
  private let sets: [CalendarSet]?
  private let metadata: [UUID: Metadata]
  private static let context = Data("dev.owncalendar.mac/private-profile/1".utf8)
  private static let limit = 16 * 1024 * 1024

  public var summary: String {
    "\(templates.count) plantillas · \(filters.count) filtros · \(sets?.count ?? 0) conjuntos · \(metadata.count) fichas"
  }
  public init(_ agenda: Agenda) {
    version = 1
    revision = UUID()
    preferences = agenda.preferences
    colors = agenda.colors
    filters = agenda.filters
    sets = agenda.calendarSets?.map { value in
      var copy = value
      copy.location = nil
      return copy
    }
    templates = agenda.templates.map { value in
      var copy = value
      copy.attachments = nil
      copy.identity = nil
      copy.remote = nil
      copy.unmapped = nil
      copy.details?.route = nil
      copy.details?.contactIDs = nil
      copy.details?.videoAccount = nil
      return copy
    }
    var entries: [UUID: Metadata] = [:]
    for item in agenda.items where item.remote == nil && item.identity == nil {
      var details = item.details
      details?.route = nil
      details?.contactIDs = nil
      details?.videoAccount = nil
      entries[item.id] = Metadata(details: details, hidden: item.hidden)
    }
    metadata = entries
  }

  public func applying(to agenda: Agenda) throws -> Agenda {
    guard version == 1 else { throw Failure("Versión de perfil no compatible") }
    if let p = preferences {
      guard (1...14).contains(p.days), (0...8).contains(p.weeks),
        (0...16).contains(p.quarterWeeks), (1...7).contains(p.firstWeekday),
        (10...24).contains(p.size), (1...10).contains(p.density)
      else { throw Failure("Preferencias fuera de rango") }
    }
    var next = agenda
    next.preferences = preferences
    next.colors = colors
    next.filters = filters
    next.calendarSets = nil
    for var set in sets ?? [] {
      set.location = agenda.calendarSets?.first { $0.id == set.id }?.location
      try next.saveSet(set)
    }
    var check = Agenda()
    check.templates = templates
    guard
      templates.allSatisfy({ $0.attachments == nil && $0.identity == nil && $0.unmapped == nil })
    else {
      throw Failure("Plantilla no válida")
    }
    _ = try Backup.decode(JSONEncoder().encode(check))
    next.templates = templates.map { template in
      var copy = template
      let existing = agenda.templates.first { $0.id == copy.id }
      copy.attachments = existing?.attachments
      copy.details?.route = nil
      copy.details?.contactIDs = nil
      copy.details?.videoAccount = nil
      if let route = existing?.details?.route { copy.local.route = route }
      if let id = existing?.details?.videoAccount { copy.local.videoAccount = id }
      if let ids = existing?.details?.contactIDs { copy.local.contactIDs = ids }
      return copy
    }
    for i in next.items.indices {
      let item = next.items[i]
      guard item.remote == nil, item.identity == nil, let entry = metadata[item.id] else {
        continue
      }
      next.items[i].details = entry.details
      next.items[i].details?.contactIDs = nil
      next.items[i].details?.videoAccount = nil
      next.items[i].details?.route = nil
      if let route = item.details?.route { next.items[i].local.route = route }
      if let id = item.details?.videoAccount { next.items[i].local.videoAccount = id }
      if let ids = item.details?.contactIDs { next.items[i].local.contactIDs = ids }
      next.items[i].hidden = entry.hidden
    }
    return next
  }

  public static func newKey() -> String {
    SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64EncodedString() }
  }
  private static func key(_ secret: String) throws -> SymmetricKey {
    guard let bytes = Data(base64Encoded: secret), bytes.count == 32 else {
      throw Failure("Usa la clave de perfil generada por ownCalendar")
    }
    return SymmetricKey(data: bytes)
  }
  private static func decode(_ file: URL, secret: String) throws -> Self? {
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    let properties = try file.resourceValues(forKeys: [
      .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
    ])
    guard properties.isRegularFile == true, properties.isSymbolicLink != true,
      let size = properties.fileSize, size <= limit
    else { throw Failure("Archivo de perfil no válido") }
    let data = try Data(contentsOf: file)
    guard data.count <= limit, data.starts(with: context) else {
      throw Failure("Formato de perfil desconocido")
    }
    let box = try AES.GCM.SealedBox(combined: data.dropFirst(context.count))
    let clear = try AES.GCM.open(box, using: key(secret), authenticating: context)
    let result = try JSONDecoder().decode(Self.self, from: clear)
    guard result.version == 1 else { throw Failure("Versión de perfil desconocida") }
    return result
  }

  public static func read(_ file: URL, secret: String) throws -> Self? {
    var error: NSError?
    var result: Result<Self?, Error>?
    NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &error) { url in
      result = Result { try decode(url, secret: secret) }
    }
    if let error { throw error }
    guard let result else { throw Failure("No se pudo leer el perfil") }
    return try result.get()
  }

  public func publish(_ file: URL, secret: String, expected: UUID?) throws {
    _ = try applying(to: Agenda())
    let data = try JSONEncoder().encode(self)
    let box = try AES.GCM.seal(data, using: Self.key(secret), authenticating: Self.context)
    guard let encrypted = box.combined, encrypted.count + Self.context.count <= Self.limit else {
      throw Failure("El perfil supera 16 MiB")
    }
    var error: NSError?
    var result: Result<Void, Error>?
    NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &error) {
      url in
      result = Result {
        guard try Self.decode(url, secret: secret)?.revision == expected else {
          throw Failure("El perfil cambió. Vuelve a comparar.")
        }
        try (Self.context + encrypted).write(to: url, options: .atomic)
      }
    }
    if let error { throw error }
    guard let result else { throw Failure("No se pudo guardar el perfil") }
    try result.get()
  }
}
