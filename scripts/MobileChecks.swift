// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

@main enum MobileChecks {
  static func main() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = LocalAgenda(directory: dir)
    let row = Item("Ejemplo")
    let created = try store.save(original: nil, changes: row)
    let reopened = LocalAgenda(directory: dir)
    guard try reopened.load() == created, let old = created.first else {
      throw Failure("Persistencia local")
    }
    var next = old
    next.title = "Edición"
    let revised = try reopened.save(original: old, changes: next)
    guard revised == [next], (try? store.save(original: old, changes: nil)) == nil,
      (try? store.save(original: nil, changes: next)) == nil,
      try store.save(original: next, changes: nil).isEmpty else {
      throw Failure("Conflicto o eliminación local")
    }
    print("Agenda móvil · persistencia, conflicto, duplicado y borrado OK")
  }
}
