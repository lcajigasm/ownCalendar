// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct GraphAgenda {
  public struct Room: Decodable, Identifiable {
    public let id: String
    public let displayName: String
    public let emailAddress: String?
    public let capacity: Int?
  }
  public struct TaskList: Decodable, Identifiable {
    public let id: String
    public let displayName: String
  }
  public struct Folder: Decodable, Identifiable {
    public let id: String
    public let name: String
    public let isDefaultCalendar: Bool
  }
  public let folders: [Folder]
  public let selectedIDs: Set<String>
  public let label: String
  public let account: String
  public let mailbox: String
  fileprivate let primaryEvents: [Item]
  public let events: [Item]
  public let tasks: [Item]
  public let lists: [TaskList]
  public let rooms: [Room]
  public let restricted: [String]
  public let rebuilt: Bool
  fileprivate let next: URL?
  fileprivate let start: Date
  public var dated: [Item] { events + tasks.filter { $0.undated != true } }
}

private struct GraphTime: Decodable {
  let dateTime: String
  let timeZone: String
  func date(dayOnly: Bool) throws -> Date {
    if dayOnly {
      let f = DateFormatter()
      f.locale = Locale(identifier: "en_US_POSIX")
      f.timeZone = .current
      f.dateFormat = "yyyy-MM-dd"
      if let day = f.date(from: String(dateTime.prefix(10))) { return day }
    } else {
      let iso = ISO8601DateFormatter()
      let value = dateTime + (timeZone == "UTC" && !dateTime.hasSuffix("Z") ? "Z" : "")
      if let date = iso.date(from: value) { return date }
      iso.formatOptions.insert(.withFractionalSeconds)
      if let date = iso.date(from: value) { return date }
    }
    throw Failure("Fecha de Microsoft no válida")
  }
}

private struct GraphEvent: Decodable {
  struct Removed: Decodable {}
  struct Meeting: Decodable { let joinUrl: String? }
  struct Place: Decodable { let displayName: String? }
  struct Guest: Decodable {
    struct Email: Decodable { let name, address: String? }
    let emailAddress: Email?
  }
  let id: String
  let isCancelled, isAllDay: Bool?
  let start, end: GraphTime?
  let subject, changeKey, iCalUId, webLink, showAs, originalStart: String?
  let location: Place?
  let onlineMeeting: Meeting?
  let attendees: [Guest]?
  let removed: Removed?
  enum CodingKeys: String, CodingKey {
    case id, isCancelled, isAllDay, start, end, subject, changeKey, iCalUId, webLink, showAs,
      originalStart, location, onlineMeeting, attendees
    case removed = "@removed"
  }
  func item(account: String, mailbox: String) throws -> Item {
    guard let start, let end else { throw Failure("Cita de Microsoft incompleta") }
    let allDay = isAllDay == true
    let time = try start.date(dayOnly: allDay)
    var row = Item(subject ?? "Ocupado", at: time)
    row.start = time
    row.end = try end.date(dayOnly: allDay)
    guard row.end >= time else { throw Failure("Horario de Microsoft no válido") }
    row.allDay = allDay
    row.confidential = true
    row.busy = showAs != "free"
    row.group = mailbox == "me" ? "Microsoft · Outlook" : "Outlook · " + mailbox
    row.uid = iCalUId ?? id
    row.link = webLink ?? ""
    row.conference = onlineMeeting?.joinUrl
    row.place = location?.displayName ?? ""
    row.guests = attendees?.compactMap { $0.emailAddress?.name ?? $0.emailAddress?.address }
    if let originalStart {
      row.original = try GraphTime(dateTime: originalStart, timeZone: "").date(dayOnly: false)
    }
    row.identify(
      RemoteKey("Microsoft Graph", account, mailbox, id, revision: changeKey),
      original: row.original)
    return row
  }
}

private struct GraphTask: Decodable {
  let id, title, status: String
  let dueDateTime: GraphTime?
  let lastModifiedDateTime: String?
  func item(account: String, list: GraphAgenda.TaskList) throws -> Item {
    let date = try dueDateTime?.date(dayOnly: true)
    var row = Item(title, at: date ?? .distantFuture)
    row.undated = date == nil
    row.task = true
    row.busy = false
    row.allDay = true
    row.confidential = true
    if let date { row.end = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? row.end }
    row.uid = id
    row.group = "To Do · " + list.displayName
    row.identify(
      RemoteKey("Microsoft To Do", account, list.id, id, revision: lastModifiedDateTime),
      original: nil)
    return row
  }
}

public enum GraphError: Error { case unauthorized, denied, expired }
public struct GraphClient {
  private struct User: Decodable {
    let id: String
    let userPrincipalName: String?
  }
  private struct Page<T: Decodable>: Decodable {
    let value: [T]
    let next, delta: URL?
    enum CodingKeys: String, CodingKey {
      case value
      case next = "@odata.nextLink"
      case delta = "@odata.deltaLink"
    }
  }
  private let token: String
  private let send: DesktopLogin.Send
  private let base = "https://graph.microsoft.com/v1.0/"
  public init(token: String, transport: DesktopLogin.Send? = nil) {
    self.token = token
    self.send = transport ?? DesktopLogin.network
  }
  private func address(_ path: String) throws -> URL {
    guard let url = URL(string: base + path) else { throw Failure("Ruta de Graph no válida") }
    return url
  }
  private func segment(_ id: String) throws -> String {
    guard !id.isEmpty, id != ".", id != "..",
      let escaped = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    else { throw Failure("Identificador de Graph no válido") }
    return escaped
  }
  private func valid(_ url: URL) -> Bool {
    url.scheme == "https" && url.host == "graph.microsoft.com" && url.port == nil && url.user == nil
      && url.password == nil && url.fragment == nil && url.path.hasPrefix("/v1.0/")
  }
  private func get<T: Decodable>(_ url: URL) async throws -> T {
    guard valid(url) else { throw Failure("Destino de Graph inesperado") }
    guard !token.isEmpty, token.utf8.allSatisfy({ (33...126).contains($0) }) else {
      throw GraphError.unauthorized
    }
    var request = URLRequest(url: url, timeoutInterval: 30)
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    request.setValue("outlook.timezone=\"UTC\"", forHTTPHeaderField: "Prefer")
    let (status, data) = try await send(request)
    switch status {
    case 200: return try JSONDecoder().decode(T.self, from: data)
    case 401: throw GraphError.unauthorized
    case 403, 404: throw GraphError.denied
    case 410: throw GraphError.expired
    default: throw Failure("Graph respondió HTTP \(status)")
    }
  }
  private func pages<T: Decodable>(_ type: T.Type, from first: URL) async throws -> ([T], URL?) {
    var url = first
    var rows = [T]()
    var visited = Set<URL>()
    while true {
      guard visited.insert(url).inserted, visited.count <= 1000 else {
        throw Failure("Paginación de Graph no válida")
      }
      let page: Page<T> = try await get(url)
      rows += page.value
      guard rows.count <= 100000 else { throw Failure("Demasiados elementos de Graph") }
      if let next = page.next {
        url = next
        continue
      }
      if let delta = page.delta, !valid(delta) { throw Failure("Cursor de Graph no válido") }
      return (rows, page.delta)
    }
  }

  public func read(
    previous: GraphAgenda? = nil, delegate: String = "", tasks: Bool = false, rooms: Bool = false,
    selectedIDs: Set<String>? = nil, now: Date = Date()
  ) async throws -> GraphAgenda {
    let user: User = try await get(address("me?$select=id,userPrincipalName"))
    let mailbox = delegate.isEmpty ? "me" : delegate.lowercased()
    guard previous == nil || previous?.account == user.id else { throw GraphError.unauthorized }
    let route =
      try mailbox == "me" ? "me/calendarView/delta" : "users/" + segment(mailbox) + "/calendarView"
    let cached = previous.flatMap { old in
      mailbox == "me" && old.mailbox == mailbox
        && abs(old.start.addingTimeInterval(365 * 86400).timeIntervalSince(now)) < 86400 ? old : nil
    }
    let start = cached?.start ?? now.addingTimeInterval(-365 * 86400)
    let end = start.addingTimeInterval(730 * 86400)
    let iso = ISO8601DateFormatter()
    let initial = try address(
      route + "?startDateTime=" + iso.string(from: start) + "&endDateTime=" + iso.string(from: end))
    var baseline = cached?.next
    let changes: ([GraphEvent], URL?)
    do { changes = try await pages(GraphEvent.self, from: baseline ?? initial) } catch GraphError
      .expired where baseline != nil
    {
      baseline = nil
      changes = try await pages(GraphEvent.self, from: initial)
    }
    guard mailbox != "me" || changes.1 != nil else {
      throw Failure("Falta el cursor final de Graph")
    }
    var events = [String: Item]()
    if baseline != nil {
      for event in cached?.primaryEvents ?? [] { if let id = event.remote { events[id] = event } }
    }
    for event in changes.0 {
      if event.removed != nil || event.isCancelled == true {
        events[event.id] = nil
        continue
      }
      let item = try event.item(account: user.id, mailbox: mailbox)
      events[event.id] = item.end > start && item.start < end ? item : nil
    }
    var restricted = [String]()
    var folders = [GraphAgenda.Folder]()
    var selected = Set(["me"])
    var combined = Array(events.values)
    if mailbox == "me", let selectedIDs {
      do {
        folders = try await pages(
          GraphAgenda.Folder.self,
          from: address("me/calendars?$select=id,name,isDefaultCalendar")
        ).0.filter { !$0.isDefaultCalendar }
        guard Set(folders.map(\.id)).count == folders.count else {
          throw Failure("Calendarios duplicados")
        }
        selected = selectedIDs.intersection(["me"] + folders.map(\.id))
        if selected.isEmpty { restricted.append("Calendarios seleccionados") }
        if !selected.contains("me") { combined = [] }
        for folder in folders where selected.contains(folder.id) {
          let path = try "me/calendars/" + segment(folder.id) + "/calendarView"
          let url = try address(
            path + "?startDateTime=" + iso.string(from: start)
              + "&endDateTime=" + iso.string(from: end))
          for event in try await pages(GraphEvent.self, from: url).0
          where event.removed == nil && event.isCancelled != true {
            var row = try event.item(account: user.id, mailbox: folder.id)
            row.group = "Outlook · " + folder.name
            combined.append(row)
          }
        }
      } catch GraphError.denied {
        restricted.append("Calendarios adicionales")
        selected = selectedIDs.intersection(["me"])
        combined = selected.isEmpty ? [] : Array(events.values)
      }
    }
    var lists = [GraphAgenda.TaskList]()
    var taskRows = [Item]()
    var places = [GraphAgenda.Room]()
    if tasks {
      do {
        lists = try await pages(GraphAgenda.TaskList.self, from: address("me/todo/lists")).0
        for list in lists {
          let path = try "me/todo/lists/" + segment(list.id) + "/tasks"
          for task in try await pages(GraphTask.self, from: address(path)).0
          where task.status != "completed" {
            taskRows.append(try task.item(account: user.id, list: list))
          }
        }
      } catch GraphError.denied {
        lists = []
        taskRows = []
        restricted.append("To Do")
      }
    }
    if rooms {
      do {
        places = try await pages(
          GraphAgenda.Room.self, from: address("places/microsoft.graph.room")
        ).0
      } catch GraphError.denied { restricted.append("Salas") }
    }
    guard Set(lists.map(\.id)).count == lists.count,
      Set(taskRows.map(\.id)).count == taskRows.count,
      Set(places.map(\.id)).count == places.count
    else { throw Failure("Datos duplicados de Graph") }
    return GraphAgenda(
      folders: folders, selectedIDs: selected, label: user.userPrincipalName ?? user.id,
      account: user.id, mailbox: mailbox, primaryEvents: Array(events.values),
      events: combined.sorted { $0.start < $1.start },
      tasks: taskRows, lists: lists, rooms: places, restricted: restricted,
      rebuilt: baseline == nil, next: changes.1, start: start)
  }
}
