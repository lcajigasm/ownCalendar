// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct GoogleCalendar: Decodable, Identifiable {
  public let id: String
  public let summary: String
  public let backgroundColor: String?
  public let primary: Bool?
  let accessRole: String
  let summaryOverride: String?
  public var name: String { summaryOverride ?? summary }
}

public struct GoogleAgenda {
  public let account: String
  public let calendar: GoogleCalendar
  public let calendars: [GoogleCalendar]
  public let lists: [TaskList]
  public fileprivate(set) var additional: [GoogleAgenda] = []
  public var events: [Item] { ownEvents + additional.flatMap(\.ownEvents) }
  fileprivate let ownEvents: [Item]
  public let tasks: [Item]
  public let rebuilt: Bool
  fileprivate let cursor: String
  fileprivate let window: Range<Date>
  fileprivate let records: [String: GoogleEvent]
  public struct TaskList: Decodable, Identifiable {
    public let id: String
    public let title: String
  }
  public var dated: [Item] { events + tasks.filter { $0.undated != true } }
}

private struct GoogleTime: Decodable {
  let date, dateTime, timeZone: String?
  func instant() throws -> Date {
    if let dateTime {
      let iso = ISO8601DateFormatter()
      if let value = iso.date(from: dateTime) { return value }
      iso.formatOptions.insert(.withFractionalSeconds)
      if let value = iso.date(from: dateTime) { return value }
    }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = date == nil ? timeZone.flatMap(TimeZone.init(identifier:)) : .current
    f.dateFormat = date == nil ? "yyyy-MM-dd'T'HH:mm:ss" : "yyyy-MM-dd"
    if let date, let result = f.date(from: date) { return result }
    if let dateTime, timeZone != nil, f.timeZone != nil, let result = f.date(from: dateTime) {
      return result
    }
    throw Failure("Fecha de Google no válida")
  }
}

private struct GoogleEvent: Decodable {
  struct Guest: Decodable { let displayName, email: String? }
  let id: String
  let status, summary, iCalUID, etag, location, description, hangoutLink, htmlLink, transparency,
    visibility: String?
  let start, end, originalStartTime: GoogleTime?
  let attendees: [Guest]?
  func item(_ account: String, _ calendar: GoogleCalendar) throws -> Item {
    guard let start, let end else { throw Failure("Evento de Google sin horario") }
    let date = try start.instant()
    var row = Item(summary ?? "Ocupado", at: date)
    row.start = date
    row.end = try end.instant()
    guard row.end >= date else { throw Failure("Intervalo de Google no válido") }
    row.allDay = start.date != nil
    if !row.allDay, let zone = start.timeZone, TimeZone(identifier: zone) != nil { row.zone = zone }
    row.original = try originalStartTime?.instant()
    row.uid = iCalUID ?? id
    row.identify(
      RemoteKey("Google Calendar", account, calendar.id, id, revision: etag), original: row.original
    )
    row.group = "Google · " + calendar.name
    row.notes = description ?? ""
    row.place = location ?? ""
    row.busy = transparency != "transparent"
    row.guests = attendees?.compactMap { $0.displayName ?? $0.email }
    row.link = htmlLink ?? ""
    row.conference = hangoutLink
    row.confidential = true
    return row
  }
}

private struct GoogleTask: Decodable {
  let id: String
  let parent, title, notes, due, status, etag: String?
  func item(_ account: String, _ list: GoogleAgenda.TaskList) throws -> Item {
    let day = try due.map {
      try GoogleTime(date: String($0.prefix(10)), dateTime: nil, timeZone: nil).instant()
    }
    var row = Item(title ?? "", at: day ?? .distantFuture)
    row.task = true
    row.uid = id
    row.notes = notes ?? ""
    row.group = "Google Tasks · " + list.title
    row.confidential = true
    row.undated = day == nil
    row.allDay = true
    if let day { row.end = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? row.end }
    func key(_ record: String) -> RemoteKey {
      RemoteKey("Google Tasks", account, list.id, record, revision: etag)
    }
    row.identify(key(id), original: nil)
    row.parent = parent.map { key($0).identifier(original: nil) }
    return row
  }
}

public enum GoogleError: Error { case unauthorized, expiredCursor, denied }
public struct GoogleClient {
  public typealias Send = DesktopLogin.Send
  private let send: Send
  private let token: String
  public init(token: String, transport: Send? = nil) {
    self.token = token
    send = transport ?? DesktopLogin.network
  }
  private struct Page<T: Decodable>: Decodable {
    let items: [T]?
    let nextPageToken, nextSyncToken: String?
  }
  private func pages<T: Decodable>(
    _ type: T.Type, _ path: String, _ params: [String: String] = [:], tasks: Bool = false
  ) async throws -> ([T], String?) {
    guard !token.isEmpty, token.utf8.allSatisfy({ (33...126).contains($0) }) else {
      throw GoogleError.unauthorized
    }
    let base =
      tasks ? "https://tasks.googleapis.com/tasks/v1/" : "https://www.googleapis.com/calendar/v3/"
    var query = params
    var visited = Set<String>()
    var rows = [T]()
    while true {
      guard var url = URLComponents(string: base + path) else {
        throw Failure("Ruta de Google no válida")
      }
      url.queryItems = query.sorted(by: { $0.key < $1.key }).map {
        URLQueryItem(name: $0.key, value: $0.value)
      }
      url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
      guard let address = url.url else { throw Failure("URL de Google no válida") }
      var request = URLRequest(url: address, timeoutInterval: 30)
      request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
      let (code, data) = try await send(request)
      switch code {
      case 200: break
      case 401: throw GoogleError.unauthorized
      case 403: throw GoogleError.denied
      case 410 where params["syncToken"] != nil: throw GoogleError.expiredCursor
      default: throw Failure("Google respondió HTTP \(code)")
      }
      let page = try JSONDecoder().decode(Page<T>.self, from: data)
      rows.append(contentsOf: page.items ?? [])
      guard rows.count <= 100000 else { throw Failure("Demasiados elementos de Google") }
      guard let next = page.nextPageToken else { return (rows, page.nextSyncToken) }
      guard !next.isEmpty, visited.insert(next).inserted, visited.count < 1000 else {
        throw Failure("Paginación de Google no válida")
      }
      query["pageToken"] = next
    }
  }
  private func segment(_ id: String) throws -> String {
    guard !id.isEmpty, id != ".", id != "..",
      let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    else { throw Failure("Identificador de Google no válido") }
    return safe
  }
  public func read(
    previous: GoogleAgenda? = nil, selection: String? = nil, selectedIDs: Set<String>? = nil,
    tasks: Bool, now: Date = Date()
  ) async throws -> GoogleAgenda {
    let calendars = try await pages(
      GoogleCalendar.self, "users/me/calendarList", ["minAccessRole": "reader"]
    ).0
    guard let primary = calendars.first(where: { $0.primary == true }),
      Set(calendars.map(\.id)).count == calendars.count
    else { throw Failure("No se encontró el calendario principal") }
    guard previous == nil || previous?.account == primary.id else { throw GoogleError.unauthorized }
    let chosen = calendars.filter { selectedIDs?.contains($0.id) == true }
    if selectedIDs != nil && chosen.isEmpty { throw GoogleError.denied }
    let wanted =
      chosen.first?.id ?? selection ?? (selectedIDs == nil ? previous?.calendar.id : nil)
      ?? primary.id
    let history = [previous].compactMap { $0 } + (previous?.additional ?? [])
    func readOne(_ wanted: String, tasks: Bool) async throws -> GoogleAgenda {
      let previous = history.first { $0.calendar.id == wanted }
      guard let selected = calendars.first(where: { $0.id == wanted }) else {
        throw GoogleError.denied
      }
      let route = try "calendars/" + segment(selected.id) + "/events"
      var cached = previous.flatMap { old in
        old.calendar.id == selected.id && old.calendar.accessRole == selected.accessRole
          && abs(old.window.lowerBound.addingTimeInterval(365 * 86400).timeIntervalSince(now))
            < 86400
          ? old : nil
      }
      let window =
        cached?.window
        ?? (now.addingTimeInterval(-365 * 86400)..<now.addingTimeInterval(365 * 86400))
      let params = ["singleEvents": "true", "showDeleted": "true", "maxResults": "250"]
      func sync(_ cursor: String?) async throws -> ([GoogleEvent], String?) {
        var query = params
        if let cursor {
          query["syncToken"] = cursor
        } else {
          let iso = ISO8601DateFormatter()
          query["timeMin"] = iso.string(from: window.lowerBound)
          query["timeMax"] = iso.string(from: window.upperBound)
        }
        return try await pages(GoogleEvent.self, route, query)
      }
      let updates: ([GoogleEvent], String?)
      do { updates = try await sync(cached?.cursor) } catch GoogleError.expiredCursor {
        cached = nil
        updates = try await sync(nil)
      }
      guard let cursor = updates.1, !cursor.isEmpty else {
        throw Failure("Google no devolvió el cursor final")
      }
      var records = cached?.records ?? [:]
      for event in updates.0 {
        if event.status == "cancelled" {
          records[event.id] = nil
          continue
        }
        let row = try event.item(primary.id, selected)
        records[event.id] =
          row.end > window.lowerBound && row.start < window.upperBound ? event : nil
      }
      let events = try records.values.map { try $0.item(primary.id, selected) }.sorted {
        $0.start < $1.start
      }
      var lists = [GoogleAgenda.TaskList]()
      var taskRows = [Item]()
      if tasks {
        lists = try await pages(GoogleAgenda.TaskList.self, "users/@me/lists", tasks: true).0
        guard Set(lists.map(\.id)).count == lists.count else { throw Failure("Listas duplicadas") }
        for list in lists {
          let route = try "lists/" + segment(list.id) + "/tasks"
          let active = try await pages(
            GoogleTask.self, route, ["showCompleted": "false", "maxResults": "100"], tasks: true
          ).0
          for task in active where task.status != "completed" {
            taskRows.append(try task.item(primary.id, list))
          }
        }
        guard Set(taskRows.map(\.id)).count == taskRows.count else {
          throw Failure("Tareas duplicadas")
        }
      }
      return GoogleAgenda(
        account: primary.id, calendar: selected, calendars: calendars, lists: lists,
        ownEvents: events,
        tasks: taskRows, rebuilt: cached == nil, cursor: cursor, window: window, records: records)
    }
    var value = try await readOne(wanted, tasks: tasks)
    for calendar in chosen.dropFirst() {
      value.additional.append(try await readOne(calendar.id, tasks: false))
    }
    return value
  }
}
