// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

/// Device-only events never flow into EventKit without a separate, explicit creation.
struct LocalAgenda {
  let file: URL

  init(directory: URL = .applicationSupportDirectory) {
    file = directory.appendingPathComponent("local-events.json")
  }

  func load() throws -> [Item] {
    guard FileManager.default.fileExists(atPath: file.path) else { return [] }
    return try JSONDecoder().decode([Item].self, from: Data(contentsOf: file))
  }

  func save(original: Item?, changes: Item?) throws -> [Item] {
    var rows = try load()
    if let original {
      guard let index = rows.firstIndex(of: original), original.identity == nil else {
        throw Failure("Esta cita ha cambiado. Vuelve a abrirla.")
      }
      rows.remove(at: index)
    }
    if var changes {
      try SystemWrite.validate(changes)
      guard changes.identity == nil, !rows.contains(where: { $0.id == changes.id }) else {
        throw Failure("La cita ya existe o pertenece a otra cuenta.")
      }
      changes.group = "En este dispositivo"
      rows.append(changes)
    }
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(),
      withIntermediateDirectories: true)
    try JSONEncoder().encode(rows).write(to: file, options: [.atomic, .completeFileProtection])
    return rows
  }
}
