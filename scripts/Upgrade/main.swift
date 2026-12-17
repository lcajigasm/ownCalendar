// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Storage
import Sync

let directory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let database = directory.appending(path: "preview.sqlite")
let snapshot = directory.appending(path: "before.sqlite")
let proof = directory.appending(path: "operation")
let date = Date(timeIntervalSince1970: 1_800_000_000)
let attachment = Attachment.Content.copy(Data("sample".utf8))
func seed() throws {
  guard !FileManager.default.fileExists(atPath: database.path) else {
    throw Failure("Expected a fresh database")
  }
  let store = try Store(database)
  var agenda = Agenda()
  var row = Item("Review", at: date)
  row.group = "Team"
  row.zone = "Europe/Madrid"
  row.frequency = .weekly
  row.excluded = [date.addingTimeInterval(604800)]
  row.attachments = [Attachment("agenda.txt", attachment)]
  row.local.annotation = "Local"
  agenda.save(row)
  agenda.templates = [Item("Template", at: date)]
  try store.commit(agenda)
  var remote = Item("Queue", at: date)
  remote.identity = RemoteKey("test", "account", "group", "remote")
  agenda.save(remote)
  var replica = Replica(account: UUID(), group: row.group)
  try replica.stage(agenda)
  let operation = try replica.prepare(row.id)
  try Data(operation.operation.uuidString.utf8).write(to: proof)
  try store.saveDraft(Item("Draft", at: date))
  try store.commit(agenda, replicas: JSONEncoder().encode([replica.id: replica]))
  try store.backup(to: snapshot)
  print("Created preview and recovery copy")
}

func verify(_ store: Store) throws {
  let agenda = try store.load()
  guard agenda.items.count == 2, let row = agenda.items.first(where: { $0.title == "Review" }),
    row.zone == "Europe/Madrid", row.frequency == .weekly,
    row.excluded == [date.addingTimeInterval(604800)],
    row.attachments?.first?.content == attachment, row.local.annotation == "Local",
    agenda.templates.first?.title == "Template", try store.drafts().map(\.title) == ["Draft"],
    try store.pending().count == 1, let data = try store.replicaData(),
    var replica = try JSONDecoder().decode([UUID: Replica].self, from: data).values.first,
    try replica.prepare(row.id).operation.uuidString == String(contentsOf: proof, encoding: .utf8),
    try store.lookup(date..<date.addingTimeInterval(3600), text: "Review") == [row.id]
  else { throw Failure("Lost data or changed pending operation") }
}

func run() throws {
  switch CommandLine.arguments.last {
  case "seed": try seed()
  case "limited", "disk-full":
    let store = try Store(database)
    try verify(store)
    var next = try store.load()
    next.items[0].attachments = [Attachment("large", .copy(Data(repeating: 42, count: 2_000_000)))]
    let draft = try store.drafts()[0]
    var changed = false
    store.didChange = { _ in changed = true }
    var failed = false
    do {
      try store.commit(next, closing: draft.id, replicas: Data())
    } catch {
      if CommandLine.arguments.last == "disk-full" {
        guard error.localizedDescription.contains("No hay espacio suficiente") else { throw error }
        print("SQLite reported a full disk on the temporary volume")
      }
      failed = true
    }
    guard !changed else { throw Failure("Notified listeners about an unsaved change") }
    guard failed else { throw Failure("Expected a file size limit failure") }
    try verify(store)
    print("Interrupted write preserved the previous revision, draft and queue")
  case "upgrade":
    print("Opening the upgraded database")
    let store = try Store(database)
    try verify(store)
    print("Rebuilding")
    try store.rebuild()
    try verify(store)
    var next = try store.load()
    next.items[0].local.annotation = "Upgraded"
    next.save(Item("After", at: date))
    try store.commit(next)
    print("Reopening")
    guard try Store(database).load() == next else { throw Failure("Reopen failed") }
    print("Validating recovery copy")
    guard
      try Store.validateRestore(snapshot) == store.load(previous: true)
    else { throw Failure("Upgrade did not persist") }
    print("Upgrade, reindexing, edit and restart passed")
  case "rollback":
    let recovered = try Store(snapshot)
    try verify(recovered)
    var agenda = try recovered.load()
    agenda.save(Item("Restored", at: date))
    try recovered.commit(agenda)
    guard try Store(snapshot).load() == agenda else { throw Failure("Recovery failed") }
    print("Original build reopened the untouched backup and saved an edit")
  default: throw Failure("Unknown stage")
  }

}
do { try run() } catch {
  print(error)
  exit(1)
}
