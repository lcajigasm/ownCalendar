// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Providers

private actor GraphStub {
  var full = 0
  var attempts = 0
  func reply(_ request: URLRequest) throws -> (Int, Data) {
    guard let url = request.url, url.host == "graph.microsoft.com", url.scheme == "https",
      request.httpMethod == "GET",
      request.value(forHTTPHeaderField: "Authorization") == "Bearer sample",
      request.value(forHTTPHeaderField: "Prefer") == "outlook.timezone=\"UTC\""
    else { throw Failure("Destino de Graph inesperado") }
    let body: String
    switch url.path {
    case "/v1.0/me": body = #"{"id":"user"}"#
    case "/v1.0/me/calendarView/delta":
      switch url.query {
      case "first":
        body =
          #"{"value":[{"id":"a","subject":"Design","start":{"dateTime":"2026-03-29T10:00:00.0000000","timeZone":"UTC"},"end":{"dateTime":"2026-03-29T11:00:00.0000000","timeZone":"UTC"},"originalStart":"2026-03-28T10:00:00Z","onlineMeeting":{"joinUrl":"https://teams.microsoft.com/test"},"attendees":[{"emailAddress":{"name":"Team"}}]}],"@odata.deltaLink":"https://graph.microsoft.com/v1.0/me/calendarView/delta?old"}"#
      case "old":
        body =
          #"{"value":[{"id":"b","@removed":{"reason":"deleted"}}],"@odata.nextLink":"https://graph.microsoft.com/v1.0/me/calendarView/delta?next"}"#
      case "next":
        attempts += 1
        if attempts == 1 { return (503, Data()) }
        body =
          #"{"value":[{"id":"a","subject":"Moved","start":{"dateTime":"2026-03-29T11:00:00","timeZone":"UTC"},"end":{"dateTime":"2026-03-29T12:00:00","timeZone":"UTC"},"originalStart":"2026-03-28T10:00:00Z","showAs":"free"}],"@odata.deltaLink":"https://graph.microsoft.com/v1.0/me/calendarView/delta?stale"}"#
      case "stale": return (410, Data())
      default:
        precondition(
          url.query?.contains("startDateTime=") == true
            && url.query?.contains("endDateTime=") == true)
        full += 1
        body =
          full == 1
          ? #"{"value":[{"id":"b","isAllDay":true,"start":{"dateTime":"2026-03-30T00:00:00","timeZone":"UTC"},"end":{"dateTime":"2026-03-31T00:00:00","timeZone":"UTC"}}],"@odata.nextLink":"https://graph.microsoft.com/v1.0/me/calendarView/delta?first"}"#
          : #"{"value":[],"@odata.deltaLink":"https://graph.microsoft.com/v1.0/me/calendarView/delta?new"}"#
      }
    case "/v1.0/me/todo/lists": body = #"{"value":[{"id":"t","displayName":"Tasks"}]}"#
    case "/v1.0/me/todo/lists/t/tasks":
      if attempts > 0 { return (403, Data()) }
      body =
        #"{"value":[{"id":"a","title":"Call","status":"notStarted","dueDateTime":{"dateTime":"2026-03-29T00:00:00","timeZone":"UTC"}},{"id":"b","title":"Plan","status":"inProgress"},{"id":"c","title":"Done","status":"completed"}]}"#
    case "/v1.0/places/microsoft.graph.room":
      if attempts > 0 { return (403, Data()) }
      body = #"{"value":[{"id":"room","displayName":"Room A","capacity":8}]}"#
    case "/v1.0/me/calendars":
      body =
        #"{"value":[{"id":"default","name":"Agenda","isDefaultCalendar":true},{"id":"extra","name":"Trabajo","isDefaultCalendar":false}]}"#
    case "/v1.0/me/calendars/extra/calendarView", "/v1.0/users/team@example.org/calendarView":
      body =
        #"{"value":[{"id":"a","subject":"Team","start":{"dateTime":"2026-03-29T10:00:00","timeZone":"UTC"},"end":{"dateTime":"2026-03-29T11:00:00","timeZone":"UTC"}}]}"#
    case "/v1.0/users/blocked/calendarView": return (403, Data())
    case "/v1.0/users/redirect/calendarView":
      body = #"{"value":[],"@odata.nextLink":"https://example.org/v1.0/me"}"#
    default: throw Failure("Ruta incorrecta de Microsoft")
    }
    return (200, Data(body.utf8))
  }
}

func verifyGraph() async throws {
  let stub = GraphStub()
  let client = GraphClient(token: "sample") { try await stub.reply($0) }
  let now = Date(timeIntervalSince1970: 1_774_742_400)
  let multi = GraphStub()
  let calendars = GraphClient(token: "sample") { try await multi.reply($0) }
  let both = try await calendars.read(selectedIDs: ["me", "extra"], now: now)
  guard both.events.count == 3, Set(both.events.map(\.id)).count == 3, both.folders.count == 1
  else { throw Failure("Calendarios simultáneos de Microsoft") }
  do {
    _ = try await calendars.read(previous: both, selectedIDs: ["extra"], now: now)
    throw Failure("Graph publicó una selección incompleta")
  } catch let error as Failure where error.localizedDescription.contains("503") {}
  let only = try await calendars.read(previous: both, selectedIDs: ["extra"], now: now)
  guard only.events.count == 1, only.events.first?.identity?.collection == "extra"
  else { throw Failure("Separación de calendarios de Microsoft") }
  let first = try await client.read(tasks: true, rooms: true, now: now)
  guard first.rebuilt, first.dated.count == 3, first.events.count == 2, first.tasks.count == 2,
    first.dated.allSatisfy({ $0.confidential && $0.remote != nil }),
    first.rooms.first?.capacity == 8,
    first.events.first?.conference == "https://teams.microsoft.com/test",
    first.events.first?.guests == ["Team"], first.events.last?.allDay == true,
    Calendar.current.component(.day, from: first.tasks[0].start) == 29
  else { throw Failure("Primera lectura de Graph") }
  do {
    _ = try await client.read(previous: first, tasks: true, rooms: true, now: now)
    throw Failure("Graph aceptó una actualización incompleta")
  } catch let error as Failure where error.localizedDescription.contains("503") {}
  let changed = try await client.read(previous: first, tasks: true, rooms: true, now: now)
  guard first.events.count == 2, !changed.rebuilt, changed.events.count == 1,
    changed.events.first?.id == first.events.first?.id, changed.events.first?.title == "Moved",
    changed.events.first?.busy == false, changed.lists.isEmpty, changed.tasks.isEmpty,
    changed.rooms.isEmpty, changed.restricted == ["To Do", "Salas"]
  else { throw Failure("Cambios de Graph") }
  let rebuilt = try await client.read(previous: changed, now: now)
  guard rebuilt.rebuilt, rebuilt.dated.isEmpty else { throw Failure("Cursor de Graph caducado") }
  let delegated = try await client.read(previous: first, delegate: "team@example.org", now: now)
  guard delegated.events.first?.title == "Team",
    delegated.events.first?.id != first.events.first?.id
  else { throw Failure("Buzón delegado") }
  do {
    _ = try await client.read(delegate: "blocked", now: now)
    throw Failure("Graph mantuvo permisos revocados")
  } catch GraphError.denied {}
  do {
    _ = try await client.read(delegate: "redirect", now: now)
    throw Failure("Graph aceptó una redirección externa")
  } catch let error as Failure where error.localizedDescription == "Destino de Graph inesperado" {}
  print(
    "Microsoft Graph · contrato simulado, cambios, salas, buzón delegado, Teams, To Do y permisos OK"
  )
}

@MainActor func verifyMicrosoftLogin() async throws {
  let login = DesktopLogin(.microsoft(rooms: false, delegated: true))
  var callback: Task<Void, Never>?
  let token = try await login.authorize(
    clientID: UUID().uuidString, secret: "", tasks: true,
    transport: { request in
      precondition(
        request.url?.absoluteString == "https://login.microsoftonline.com/common/oauth2/v2.0/token")
      precondition(!String(decoding: request.httpBody!, as: UTF8.self).contains("client_secret"))
      return (200, Data(#"{"access_token":"sample","refresh_token":"first+grant"}"#.utf8))
    },
    open: { url in
      let params = Dictionary(
        uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
          .map { ($0.name, $0.value!) })
      let scope = params["scope"]!
      precondition(scope.contains("offline_access"))
      precondition(
        url.host == "login.microsoftonline.com" && scope.contains("Calendars.Read.Shared")
          && scope.contains("Tasks.Read") && !scope.contains("Place.Read.All"))
      let redirect = params["redirect_uri"]!
      precondition(redirect.hasPrefix("http://localhost:"))
      callback = Task {
        do {
          let (_, reply) = try await URLSession.shared.data(
            from: URL(string: redirect + "?code=test&state=" + params["state"]!)!)
          precondition((reply as? HTTPURLResponse)?.statusCode == 200)
        } catch { login.cancel() }
      }
      return true
    })
  await callback?.value
  let renewed = try await login.renew("first+grant", clientID: UUID().uuidString) { request in
    let body = String(decoding: request.httpBody!, as: UTF8.self)
    precondition(
      request.url?.host == "login.microsoftonline.com" && !body.contains("client_secret"))
    return (200, Data(#"{"access_token":"new","refresh_token":"rotated"}"#.utf8))
  }
  guard renewed == "new", login.refreshToken == "rotated" else {
    throw Failure("Rotación Microsoft")
  }
  guard token == "sample" else { throw Failure("OAuth Microsoft") }
  print("Microsoft · autorización local con permisos selectivos OK")
}
