// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct TodoistList: Decodable, Identifiable {
  public let id: String
  public let name: String
  public let projectId: String?
  let isDeleted: Bool?
  let isArchived: Bool?
}

public struct TodoistTask: Decodable, Identifiable {
  public struct Due: Decodable {
    public let date: String
    public let timezone: String?
    public let string: String?
    public let isRecurring: Bool?
    public var instant: Date? {
      let iso = ISO8601DateFormatter()
      if let value = iso.date(from: date) { return value }
      iso.formatOptions.insert(.withFractionalSeconds)
      if let value = iso.date(from: date) { return value }
      let dateFormat = DateFormatter()
      dateFormat.locale = Locale(identifier: "en_US_POSIX")
      dateFormat.timeZone = timezone.flatMap(TimeZone.init(identifier:)) ?? .current
      dateFormat.dateFormat = date.count == 10 ? "yyyy-MM-dd" : "yyyy-MM-dd'T'HH:mm:ss"
      return dateFormat.date(from: date)
    }
  }
  public let id: String
  public let content: String
  public let projectId: String
  public let sectionId: String?
  public let parentId: String?
  public let labels: [String]
  public let priority: Int
  public let due: Due?
  public let updatedAt: String?
  let checked: Bool?
  let isDeleted: Bool?
}

public struct TodoistBoard {
  public let account: String
  public let projects: [TodoistList]
  public let sections: [TodoistList]
  public let tasks: [TodoistTask]
  public func datedItems() -> [Item] {
    let projects = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.name) })
    let sections = Dictionary(uniqueKeysWithValues: sections.map { ($0.id, $0.name) })
    return tasks.compactMap { task in
      guard let due = task.due, let date = due.instant else { return nil }
      var row = Item(task.content, at: date)
      row.uid = task.id
      row.identify(
        RemoteKey("Todoist", account, task.projectId, task.id, revision: task.updatedAt),
        original: nil)
      row.task = true
      row.group = "Todoist · " + (projects[task.projectId] ?? task.projectId)
      row.allDay = due.date.count == 10
      if row.allDay {
        row.end = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? row.end
      }
      row.tags = task.labels.joined(separator: ", ")
      row.section = task.sectionId.flatMap { sections[$0] }
      row.priority = [0, 0, 9, 5, 1][task.priority]
      row.confidential = true
      return row
    }
  }
}

public enum TodoistChange {
  case add(project: String, section: String?, title: String, priority: Int)
  case rename(TodoistTask, String)
  case close(TodoistTask)
}

public enum TodoistFailure: Error { case acceptedWithoutRefresh }

public actor TodoistClient {
  public static let url = URL(string: "https://api.todoist.com/api/v1/sync")!
  public typealias Send = @Sendable (URLRequest) async throws -> (Int, Data)
  private let file: URL
  private let send: Send
  private var busy = false
  private struct Pending: Codable {
    let account: String
    let id: String
    let command: Command
    struct Command: Codable {
      enum Kind: String, Codable {
        case add = "item_add"
        case rename = "item_update"
        case close = "item_close"
      }
      let uuid: String
      let type: Kind
      let tempId: String?
      let args: Args
    }
    struct Args: Codable {
      var id: String?
      var content: String?
      var priority: Int?
      var projectId: String?
      var sectionId: String?
    }
  }
  private struct Reply: Decodable {
    struct User: Decodable { let id: String }
    let user: User
    let fullSync: Bool
    let projects: [TodoistList]
    let sections: [TodoistList]
    let items: [TodoistTask]
  }
  public init(file: URL, transport: Send? = nil) {
    self.file = file
    send =
      transport ?? { request in
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpShouldSetCookies = false
        let session = URLSession(
          configuration: config, delegate: RejectRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
          throw Failure("Respuesta de Todoist no válida")
        }
        var data = Data()
        for try await byte in bytes {
          guard data.count < 20_000_000 else {
            throw Failure("La respuesta de Todoist supera el límite")
          }
          data.append(byte)
        }
        return (http.statusCode, data)
      }
  }
  private func post(_ fields: [String: String], _ token: String) async throws -> Data {
    guard !token.isEmpty, !token.contains(where: { $0.isWhitespace }) else {
      throw Failure("Token no válido")
    }
    var request = URLRequest(url: Self.url, timeoutInterval: 30)
    request.httpMethod = "POST"
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
    request.httpBody = Data(
      fields.sorted { $0.key < $1.key }.map { key, value in
        key + "=" + value.addingPercentEncoding(withAllowedCharacters: allowed)!
      }.joined(separator: "&").utf8)
    let (code, data) = try await send(request)
    guard code == 200 else { throw Failure("Todoist respondió HTTP \(code)") }
    return data
  }
  public func read(token: String) async throws -> TodoistBoard {
    let bytes = try await post(
      ["sync_token": "*", "resource_types": #"["user","projects","sections","items"]"#], token)
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let reply = try decoder.decode(Reply.self, from: bytes)
    guard reply.fullSync, !reply.user.id.isEmpty,
      Set(reply.projects.map(\.id)).count == reply.projects.count,
      Set(reply.sections.map(\.id)).count == reply.sections.count,
      Set(reply.items.map(\.id)).count == reply.items.count,
      reply.items.allSatisfy({ (1...4).contains($0.priority) })
    else { throw Failure("Datos de Todoist incompletos") }
    return TodoistBoard(
      account: reply.user.id,
      projects: reply.projects.filter { $0.isDeleted != true && $0.isArchived != true },
      sections: reply.sections.filter { $0.isDeleted != true && $0.isArchived != true },
      tasks: reply.items.filter { $0.isDeleted != true && $0.checked != true })
  }
  public func hasPending() -> Bool { FileManager.default.fileExists(atPath: file.path) }
  public func review(account: String) throws -> String {
    let entry = try JSONDecoder().decode(Pending.self, from: Data(contentsOf: file))
    guard entry.account == account else {
      throw Failure("Reconecta la cuenta original para revisar el envío pendiente")
    }
    let args = entry.command.args
    switch entry.command.type {
    case .add: return "Crear en proyecto " + (args.projectId ?? "") + " · " + (args.content ?? "")
    case .rename: return "Renombrar " + (args.id ?? "") + " · " + (args.content ?? "")
    case .close: return "Completar " + (args.id ?? "")
    }
  }
  public func discard(account: String) throws {
    guard !busy else { throw Failure("Envío en curso") }
    if hasPending() {
      _ = try review(account: account)
      try FileManager.default.removeItem(at: file)
    }
  }
  private func command(_ action: TodoistChange, board: TodoistBoard) throws -> Pending {
    var args = Pending.Args()
    let type: Pending.Command.Kind
    var temp: String?
    switch action {
    case .add(let project, let section, let title, let priority):
      guard board.projects.contains(where: { $0.id == project }), (1...4).contains(priority) else {
        throw Failure("Proyecto o prioridad no válidos")
      }
      if let section {
        guard board.sections.contains(where: { $0.projectId == project && $0.id == section })
        else { throw Failure("Sección no válida") }
        args.sectionId = section
      }
      args.content = title
      args.projectId = project
      args.priority = priority
      type = .add
      temp = UUID().uuidString.lowercased()
    case .rename(let item, _), .close(let item):
      guard let current = board.tasks.first(where: { $0.id == item.id }),
        current.updatedAt == item.updatedAt, current.content == item.content,
        current.projectId == item.projectId, current.due?.date == item.due?.date
      else { throw Failure("Tarea modificada. Actualiza la lista antes de continuar.") }
      args.id = item.id
      if case .rename(_, let title) = action {
        args.content = title
        type = .rename
      } else {
        type = .close
      }
    }
    if let title = args.content,
      title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
      throw Failure("Falta el título")
    }
    let id = UUID().uuidString.lowercased()
    return Pending(
      account: board.account, id: id, command: .init(uuid: id, type: type, tempId: temp, args: args)
    )
  }
  public func apply(_ change: TodoistChange?, account: String, token: String) async throws
    -> TodoistBoard
  {
    guard !busy else { throw Failure("Envío en curso") }
    busy = true
    defer { busy = false }
    let board = try await read(token: token)
    guard board.account == account else { throw Failure("Cuenta de Todoist distinta") }
    let operation: Pending
    if let change {
      guard !hasPending() else { throw Failure("Revisa el envío anterior") }
      operation = try command(change, board: board)
      try JSONEncoder().encode(operation).write(to: file, options: .atomic)
    } else {
      operation = try JSONDecoder().decode(Pending.self, from: Data(contentsOf: file))
      guard operation.account == account else { throw Failure("Reconecta la cuenta original") }
    }
    guard operation.command.uuid == operation.id, UUID(uuidString: operation.id) != nil else {
      throw Failure("Operación dañada")
    }
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    encoder.outputFormatting = [.sortedKeys]
    let data = try await post(
      ["commands": String(decoding: try encoder.encode([operation.command]), as: UTF8.self)], token)
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let status = json["sync_status"] as? [String: Any], let outcome = status[operation.id]
    else { throw Failure("Todoist no confirmó la operación") }
    guard outcome as? String == "ok" else {
      throw Failure("Operación rechazada. Revisa permisos y datos antes de reintentar o descartar.")
    }
    try FileManager.default.removeItem(at: file)
    do { return try await read(token: token) } catch {
      throw TodoistFailure.acceptedWithoutRefresh
    }
  }
}
