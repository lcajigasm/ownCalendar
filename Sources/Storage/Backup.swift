// SPDX-License-Identifier: MPL-2.0
import CryptoKit
import Domain
import Foundation

public enum Backup {
  private struct Envelope: Codable {
    let version: Int
    let digest: Data
    let data: Data
  }
  public static func encode(_ agenda: Agenda) throws -> Data {
    let data = try JSONEncoder().encode(agenda)
    return try JSONEncoder().encode(
      Envelope(version: 1, digest: Data(SHA256.hash(data: data)), data: data))
  }
  public static func decode(_ source: Data) throws -> Agenda {
    let decoder = JSONDecoder()
    let payload: Data
    if let box = try? decoder.decode(Envelope.self, from: source) {
      guard box.version == 1, Data(SHA256.hash(data: box.data)) == box.digest else {
        throw Failure("Versión no reconocida o copia dañada")
      }
      payload = box.data
    } else {
      payload = source
    }
    let agenda = try decoder.decode(Agenda.self, from: payload)
    guard Set(agenda.items.map(\.id)).count == agenda.items.count,
      Set(agenda.templates.map(\.id)).count == agenda.templates.count,
      (agenda.items + agenda.templates).allSatisfy({ row in
        row.start < row.end && (1...999).contains(row.interval) && (-1...525600).contains(row.alert)
          && (0...1440).contains(row.travel) && row.remote == nil
          && (0...1_000_000).contains(row.count) && (1...7).contains(row.lastWeekday ?? 1)
          && row.validRecurrenceFields
          && (TimeZone(identifier: row.zone) != nil || row.customZoneName != nil)
          && row.validEmbeddedZone
      })
    else { throw Failure("Copia no válida") }
    return agenda
  }
}
extension Agenda {
  public func archivalCandidates(before date: Date) -> [Item] {
    let active = Set(
      items.filter {
        $0.original != nil || $0.frequency != .once || $0.successor != nil || $0.extraDates != nil
      }.map(\.uid))
    let successors = Set(items.compactMap(\.successor))
    return items.filter {
      !active.contains($0.uid) && !successors.contains($0.id) && $0.end < date
        && (!$0.task || $0.done)
    }
  }
}

public struct Rotation {
  let directory: URL
  public init(directory: URL) { self.directory = directory }
  public func snapshots() throws -> [URL] {
    let fm = FileManager.default
    try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    return try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).filter {
      $0.lastPathComponent.hasPrefix("ownCalendar-") && $0.pathExtension == "json"
        && Int($0.deletingPathExtension().lastPathComponent.dropFirst(12)) != nil
    }.sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
  public func save(_ agenda: Agenda, at date: Date = Date(), keep: Int = 14) throws {
    guard keep > 0 else { throw Failure("Retención no válida") }
    let name =
      "ownCalendar-\(Int(Calendar.current.startOfDay(for:date).timeIntervalSince1970)).json"
    let existing = try snapshots()
    guard !existing.contains(where: { $0.lastPathComponent == name }) else { return }
    let url = directory.appending(path: name)
    try Backup.encode(agenda).write(to: url, options: .atomic)
    guard try Backup.decode(Data(contentsOf: url)) == agenda else {
      throw Failure("No se pudo verificar la copia local")
    }
    for old in existing.dropFirst(keep - 1) { try FileManager.default.removeItem(at: old) }
  }
}
