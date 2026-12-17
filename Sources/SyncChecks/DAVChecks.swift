// SPDX-License-Identifier: MPL-2.0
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
  let rebuild = stage == "rebuild"
  let snapshot = try await client.read(
    id: previous.id, name: "Agenda", previous: rebuild ? [] : previous.items,
    revisions: rebuild ? [:] : previous.revisions)
  let changed = ["edited", "deleted", "catchup", "rebuild"].contains(stage)
  let deleted = ["deleted", "catchup", "rebuild"].contains(stage)
  let downloads = ["initial": 2, "edited": 1, "catchup": 1, "rebuild": 1]
  let events = snapshot.items.filter { !$0.task }
  guard snapshot.items.count == (deleted ? 2 : 3),
    snapshot.fetched == downloads[stage, default: 0],
    let event = events.first(where: { $0.original == nil }),
    let moved = events.first(where: { $0.original != nil }),
    moved.uid == event.uid, moved.id != event.id, moved.title == "Moved",
    moved.original == event.start.addingTimeInterval(7 * 86400),
    moved.start == event.start.addingTimeInterval(7 * 86400 + 4 * 3600),
    event.frequency == .weekly, event.count == 3,
    event.participants?.contains(where: { $0.response == "ACCEPTED" }) == true,
    event.unmapped?.contains("X-PRIVATE-PROVIDER:keep") == true,
    event.unmapped?.contains("ATTACH:https://files.example.invalid/example") == true,
    event.attachments == nil,
    event.title == (changed ? "Changed" : "Review"),
    events.allSatisfy({
      $0.alert == -1 && $0.alarms == nil && $0.confidential && $0.identity != nil
    }),
    stage == "initial"
      || Set(previous.items.filter { !$0.task }.map(\.id)) == Set(events.map(\.id)),
    deleted
      || snapshot.items.contains(where: {
        $0.task && $0.title == "Task" && $0.progress == 20 && $0.priority == 4
      })
  else {
    throw Failure(
      "Resultado incorrecto en \(stage), \(snapshot.items.count) elementos y \(snapshot.fetched) descargas"
    )
  }
  let visible = ReadOnlySource(events, origin: "CalDAV", updated: nil)
    .read(event.start..<event.start.addingTimeInterval(22 * 86400))
  guard
    visible.map(\.start).sorted() == [
      event.start, moved.start, event.start.addingTimeInterval(14 * 86400),
    ]
  else { throw Failure("La excepción CalDAV se duplicó o desapareció") }
  let saved = DAVCache(id: previous.id, items: snapshot.items, revisions: snapshot.revisions)
  try JSONEncoder().encode(saved).write(to: file, options: .atomic)
  print(stage, snapshot.items.count, "elementos", snapshot.fetched, "descargas")
}
