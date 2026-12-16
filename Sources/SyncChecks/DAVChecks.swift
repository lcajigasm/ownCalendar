import Domain
import Foundation
import Providers

private struct DAVCache: Codable {
  let id: UUID
  let items: [Item]
  let revisions: [String: DAVRevision]
}
func verifyCalDAV(_ arguments: [String]) async throws {
  guard arguments.count == 5, let port = UInt16(arguments[2]),
    let root = URL(string: "http://127.0.0.1:\(port)/")
  else { throw Failure("Prueba CalDAV incorrecta") }
  let file = URL(fileURLWithPath: arguments[3])
  let stage = arguments[4]
  let previous =
    stage == "initial"
    ? DAVCache(id: UUID(), items: [], revisions: [:])
    : try JSONDecoder().decode(DAVCache.self, from: Data(contentsOf: file))
  let origin = try CalDAV(url: root, user: "user", password: "demo")
  let collections = try await origin.discover()
  guard let calendar = collections.first(where: { $0.id.lastPathComponent == "test" }) else {
    throw Failure("Falta colección")
  }
  let client = try CalDAV(url: calendar.id, user: "user", password: "demo")
  let snapshot = try await client.read(
    id: previous.id, name: "Agenda", previous: previous.items, revisions: previous.revisions)
  let changed = stage == "edited" || stage == "deleted"
  guard snapshot.items.count == (stage == "deleted" ? 1 : 2),
    snapshot.fetched == (stage == "initial" ? 2 : stage == "edited" ? 1 : 0),
    let event = snapshot.items.first(where: { !$0.task }),
    event.title == (changed ? "Changed" : "Review"),
    event.alert == -1, event.alarms == nil, event.identity != nil,
    previous.items.first(where: { !$0.task })?.id == event.id || stage == "initial",
    stage == "deleted" || snapshot.items.contains(where: { $0.task && $0.title == "Task" })
  else {
    throw Failure(
      "Resultado incorrecto en \(stage), \(snapshot.items.count) elementos y \(snapshot.fetched) descargas"
    )
  }
  let saved = DAVCache(id: previous.id, items: snapshot.items, revisions: snapshot.revisions)
  try JSONEncoder().encode(saved).write(to: file, options: .atomic)
  print(stage, snapshot.items.count, "elementos", snapshot.fetched, "descargas")
}
