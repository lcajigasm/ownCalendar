// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Providers

private actor TodoistStub {
  private var created: String?
  private var title = "Weekly"
  private var next = "2026-03-27T18:00:00Z"
  private var operations = Set<String>()
  private var lost: Data?
  var writes: Int { operations.count }
  func reply(_ request: URLRequest) throws -> (Int, Data) {
    precondition(
      request.url?.absoluteString == "https://api.todoist.com/api/v1/sync"
        && request.httpMethod == "POST")
    precondition(
      request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
    let token = request.value(forHTTPHeaderField: "Authorization")
    if token == "Bearer expired" { return (401, Data()) }
    var components = URLComponents()
    components.percentEncodedQuery = String(decoding: request.httpBody!, as: UTF8.self)
    let fields = Dictionary(
      uniqueKeysWithValues: components.queryItems!.map { ($0.name, $0.value!) })
    if let raw = fields["commands"] {
      let commands = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as! [[String: Any]]
      precondition(commands.count == 1 && token == "Bearer fake-token")
      let command = commands[0]
      let args = command["args"] as! [String: Any]
      let id = command["uuid"] as! String
      precondition(UUID(uuidString: id) != nil)
      if operations.insert(id).inserted {
        switch command["type"] as! String {
        case "item_add":
          precondition(
            command["temp_id"] is String && args["project_id"] as? String == "project"
              && args["section_id"] as? String == "section")
          precondition(args["priority"] as? Int == 4 && created == nil)
          created = args["content"] as? String
          lost = request.httpBody
          throw URLError(.timedOut)
        case "item_update":
          precondition(args.count == 2 && args["id"] as? String == "weekly")
          title = args["content"] as! String
        case "item_close":
          precondition(args.count == 1 && args["id"] as? String == "weekly")
          next = "2026-04-03T18:00:00Z"
        default: fatalError("Unexpected command")
        }
      } else {
        precondition(request.httpBody == lost)
      }
      return (200, try JSONSerialization.data(withJSONObject: ["sync_status": [id: "ok"]]))
    }
    precondition(
      fields["sync_token"] == "*"
        && fields["resource_types"] == #"["user","projects","sections","items"]"#)
    var items: [[String: Any]] = [
      [
        "id": "weekly", "project_id": "project", "section_id": "section", "content": title,
        "labels": ["Planning"], "priority": 4,
        "due": ["date": next, "is_recurring": true, "string": "every Friday"] as [String: Any],
        "unmapped": "do not echo",
      ],
      [
        "id": "old", "project_id": "project", "content": "Done", "checked": true, "priority": 1,
        "labels": [],
      ],
    ]
    if let created {
      items.append([
        "id": "new", "project_id": "project", "content": created, "priority": 4, "labels": [],
      ])
    }
    let data: [String: Any] = [
      "full_sync": true, "user": ["id": token == "Bearer another" ? "B" : "A"], "items": items,
      "projects": [["id": "project", "name": "Office"]],
      "sections": [["id": "section", "name": "Work", "project_id": "project"]],
    ]
    return (200, try JSONSerialization.data(withJSONObject: data))
  }
}

func verifyTodoist() async throws {
  let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  let server = TodoistStub()
  let transport: TodoistClient.Send = { try await server.reply($0) }
  let client = TodoistClient(file: file, transport: transport)
  let token = "fake-token"
  do {
    _ = try await client.read(token: "expired")
    fatalError("Expired token")
  } catch let error as Failure { precondition(error.localizedDescription.contains("401")) }
  let initial = try await client.read(token: token)
  let rows = initial.datedItems()
  guard let task = initial.tasks.first, initial.tasks.count == 1, rows.count == 1,
    rows[0].section == "Work", rows[0].priority == 1, rows[0].tags == "Planning",
    rows[0].confidential, rows[0].identity?.account == "A", task.due?.isRecurring == true
  else { throw Failure("Todoist · proyección") }
  let add = TodoistChange.add(
    project: "project", section: "section", title: "A+B & envío", priority: 4)
  do {
    _ = try await client.apply(add, account: "A", token: token)
    fatalError("Falta pérdida de respuesta")
  } catch URLError.timedOut {}
  let persisted = try String(contentsOf: file, encoding: .utf8)
  precondition(!persisted.contains(token))
  let restarted = TodoistClient(file: file, transport: transport)
  do {
    _ = try await restarted.apply(nil, account: "B", token: "another")
    fatalError("Cuenta incorrecta")
  } catch is Failure {}
  do {
    _ = try await restarted.apply(add, account: "A", token: token)
    fatalError("Alta repetida")
  } catch is Failure {}
  let retry = try await restarted.apply(nil, account: "A", token: token)
  precondition(
    retry.tasks.count == 2 && retry.tasks.last?.content == "A+B & envío"
      && retry.datedItems().count == 1)
  let renamed = try await restarted.apply(.rename(task, "Review"), account: "A", token: token)
  precondition(renamed.tasks.first?.content == "Review")
  do {
    _ = try await restarted.apply(.close(task), account: "A", token: token)
    fatalError("Cambio concurrente")
  } catch is Failure {}
  let closed = try await restarted.apply(.close(renamed.tasks[0]), account: "A", token: token)
  let count = await server.writes
  precondition(
    closed.datedItems()[0].start.timeIntervalSince(rows[0].start) == 604800 && count == 3
      && !FileManager.default.fileExists(atPath: file.path))
  print("Todoist · contrato simulado, cuentas, altas, conflictos, cambios y recurrencia OK")
}
