// SPDX-License-Identifier: MPL-2.0
import CryptoKit
import Domain
import Foundation
import Providers

private actor GoogleStub {
  var full = 0
  var attempts = 0
  func reply(_ request: URLRequest) throws -> (Int, Data) {
    guard let url = request.url,
      let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
      request.httpMethod == "GET",
      request.value(forHTTPHeaderField: "Authorization") == "Bearer sample",
      url.scheme == "https", !url.absoluteString.contains("sample")
    else { throw Failure("Petición de Google no válida") }
    let params = Dictionary(
      uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    let page = params["pageToken"]
    let cursor = params["syncToken"]
    let result: String
    if url.host == "tasks.googleapis.com" {
      switch url.path {
      case "/tasks/v1/users/@me/lists": result = #"{"items":[{"id":"L","title":"Work"}]}"#
      case "/tasks/v1/lists/L/tasks":
        precondition(params["showCompleted"] == "false")
        result =
          #"{"items":[{"id":"1","title":"Project","etag":"a"},{"id":"2","title":"Draft","parent":"1","due":"2026-03-29T00:00:00Z","etag":"b"},{"id":"3","status":"completed"}]}"#
      default: throw Failure("Ruta de Tasks incorrecta")
      }
    } else {
      precondition(url.host == "www.googleapis.com")
      switch url.lastPathComponent {
      case "calendarList":
        result =
          page == nil
          ? #"{"items":[{"id":"me@example.org","summary":"My calendar","primary":true,"accessRole":"owner"}],"nextPageToken":"cal"}"#
          : ##"{"items":[{"id":"team","summary":"Team","summaryOverride":"Design","backgroundColor":"#123456","accessRole":"reader"}]}"##
      case "events":
        precondition(params["singleEvents"] == "true" && params["showDeleted"] == "true")
        if cursor == nil {
          precondition(params["timeMin"] != nil && params["timeMax"] != nil)
          full += 1
          if url.path.contains("/team/") {
            result =
              #"{"items":[{"id":"a","summary":"Shared","start":{"date":"2026-03-29"},"end":{"date":"2026-03-30"}}],"nextSyncToken":"shared"}"#
          } else if full == 1 {
            result =
              #"{"items":[{"id":"a","summary":"First","iCalUID":"series","originalStartTime":{"dateTime":"2026-03-28T10:00:00Z"},"start":{"dateTime":"2026-03-28T10:00:00Z"},"end":{"dateTime":"2026-03-28T11:00:00Z"}},{"id":"b","start":{"date":"2026-03-30"},"end":{"date":"2026-03-31"}}],"nextSyncToken":"c+1"}"#
          } else {
            result = #"{"nextSyncToken":"new"}"#
          }
        } else {
          precondition(params["timeMin"] == nil && params["timeMax"] == nil)
          if cursor == "next" { return (410, Data()) }
          precondition(cursor == "c+1" && url.absoluteString.contains("c%2B1"))
          if page == nil {
            result = #"{"items":[{"id":"b","status":"cancelled"}],"nextPageToken":"p"}"#
          } else {
            precondition(page == "p")
            attempts += 1
            if attempts == 1 { return (503, Data()) }
            result =
              #"{"items":[{"id":"a","summary":"Moved","etag":"2","iCalUID":"series","originalStartTime":{"dateTime":"2026-03-28T10:00:00Z"},"start":{"dateTime":"2026-03-29T11:00:00.000+02:00","timeZone":"Europe/Madrid"},"end":{"dateTime":"2026-03-29T12:00:00+02:00"},"transparency":"transparent","hangoutLink":"https://meet.google.com/example","attendees":[{"displayName":"Guest"}]}],"nextSyncToken":"next"}"#
          }
        }
      default: throw Failure("Ruta de Calendar incorrecta")
      }
    }
    return (200, Data(result.utf8))
  }
}

func verifyGoogle() async throws {
  let multi = GoogleStub()
  let both = try await GoogleClient(token: "sample") { try await multi.reply($0) }
    .read(
      selectedIDs: ["me@example.org", "team"], tasks: true,
      now: Date(timeIntervalSince1970: 1_774_742_400))
  guard both.events.count == 3, Set(both.events.map(\.id)).count == 3,
    both.additional.count == 1, both.additional[0].tasks.isEmpty, both.tasks.count == 2
  else { throw Failure("Calendarios simultáneos de Google") }
  var book = AccountBook<String, String>()
  for account in ["A", "B", "A"] {
    var event = Item("Reunión", at: Date())
    event.identify(RemoteKey("Google Calendar", account, "shared", "1"), original: nil)
    book.save(
      id: [account], label: account, client: account, snapshot: account,
      items: [event], origin: "Google")
  }
  guard book.entries.count == 2, Set(book.sources.flatMap(\.items).map(\.id)).count == 2,
    Set(book.sources.flatMap(\.items).map(\.group)).count == 2
  else { throw Failure("Se mezclaron las cuentas o se duplicó una reconexión") }
  book.show(false)
  guard book.sources.count == 1, book.current?.client == "A" else { throw Failure("Visibilidad") }
  book.selection = nil
  guard book.current == nil, book.entries.count == 2 else { throw Failure("Alta sin reemplazo") }
  book.selection = ["B"]
  book.disconnect()
  guard book.sources.isEmpty, book.current?.client == "A" else {
    throw Failure("Desconexión aislada")
  }
  book.show(true)
  guard book.sources.count == 1 else { throw Failure("Restaurar cuenta") }
  let stub = GoogleStub()
  let client = GoogleClient(token: "sample") { try await stub.reply($0) }
  let now = Date(timeIntervalSince1970: 1_774_742_400)
  let first = try await client.read(tasks: true, now: now)
  guard first.events.count == 2, first.tasks.count == 2, first.tasks[1].parent == first.tasks[0].id,
    first.dated.count == 3, first.dated.allSatisfy({ $0.confidential && $0.remote != nil }),
    Calendar.current.component(.day, from: first.tasks[1].start) == 29,
    first.calendars.count == 2, first.rebuilt
  else { throw Failure("Primera lectura de Google") }
  do {
    _ = try await client.read(previous: first, tasks: true, now: now)
    throw Failure("Google aceptó una página incompleta")
  } catch let error as Failure where error.localizedDescription.contains("503") {}
  let changed = try await client.read(previous: first, tasks: true, now: now)
  guard first.events.count == 2, !changed.rebuilt, changed.events.count == 1,
    let row = changed.events.first,
    row.id == first.events[0].id, row.title == "Moved", row.zone == "Europe/Madrid", !row.busy,
    row.guests == ["Guest"], row.conference == "https://meet.google.com/example"
  else { throw Failure("Cambios de Google") }
  let recovered = try await client.read(previous: changed, tasks: false, now: now)
  guard recovered.rebuilt, recovered.dated.isEmpty else {
    throw Failure("Reconstrucción tras HTTP 410")
  }
  let shared = try await client.read(previous: recovered, selection: "team", tasks: false, now: now)
  guard shared.rebuilt, shared.calendar.name == "Design",
    shared.calendar.backgroundColor == "#123456",
    shared.events.first?.allDay == true, shared.events.first?.id != row.id
  else { throw Failure("Calendario compartido") }
  for status in [401, 403] {
    let rejected = GoogleClient(token: "sample") { _ in (status, Data()) }
    do {
      _ = try await rejected.read(previous: shared, tasks: false, now: now)
      throw Failure("Google mantuvo el acceso")
    } catch GoogleError.denied where status == 403 {} catch GoogleError.unauthorized
      where status == 401
    {}
  }
  print(
    "Google Calendar y Tasks · contrato simulado, paginación, cambios, HTTP 410, permisos y subtareas OK"
  )
}

@MainActor func verifyGoogleLogin() async throws {
  let login = DesktopLogin()
  let client = "local.apps.googleusercontent.com"
  var callbackTask: Task<Void, Never>?
  let token = try await login.authorize(
    clientID: client, secret: "local+foo", tasks: true,
    transport: { request in
      precondition(
        request.url?.absoluteString == "https://oauth2.googleapis.com/token"
          && request.httpMethod == "POST")
      var form = URLComponents()
      form.percentEncodedQuery = String(decoding: request.httpBody!, as: UTF8.self)
      let args = Dictionary(uniqueKeysWithValues: form.queryItems!.map { ($0.name, $0.value!) })
      let digest = Data(SHA256.hash(data: Data(args["code_verifier"]!.utf8))).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
      precondition(args["code"] == digest && args["client_secret"] == "local+foo")
      return (200, Data(#"{"access_token":"sample","refresh_token":"first+grant"}"#.utf8))
    },
    open: { url in
      let params = Dictionary(
        uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
          .map { ($0.name, $0.value!) })
      precondition(url.host == "accounts.google.com" && params["code_challenge_method"] == "S256")
      precondition(
        params["access_type"] == "offline" && params["prompt"]?.contains("consent") == true)
      precondition(params["scope"]!.contains("tasks.readonly") && params["client_secret"] == nil)
      let origin = params["redirect_uri"]!
      precondition(origin.hasPrefix("http://127.0.0.1:"))
      callbackTask = Task {
        do {
          for state in ["wrong", params["state"]!] {
            let callback = URL(
              string: origin + "?state=" + state + "&code=" + params["code_challenge"]!)!
            let (_, response) = try await URLSession.shared.data(from: callback)
            precondition(
              (response as? HTTPURLResponse)?.statusCode == (state == "wrong" ? 400 : 200))
          }
        } catch { login.cancel() }
      }
      return true
    })
  await callbackTask?.value
  guard login.refreshToken == "first+grant" else { throw Failure("Falta permiso sin conexión") }
  let refreshed = try await login.renew("first+grant", clientID: client, secret: "local+foo") {
    request in
    let body = String(decoding: request.httpBody!, as: UTF8.self)
    precondition(
      request.url?.host == "oauth2.googleapis.com" && body.contains("grant_type=refresh%5Ftoken")
        && body.contains("refresh_token=first%2Bgrant")
        && body.contains("client_secret=local%2Bfoo"))
    return (200, Data(#"{"access_token":"new"}"#.utf8))
  }
  guard refreshed == "new", login.refreshToken == "first+grant" else {
    throw Failure("Renovación Google")
  }
  if ProcessInfo.processInfo.environment["OWNCAL_TEST_LOGIN_KEYCHAIN"] == "1" {
    let service = "test." + UUID().uuidString
    let vault = LoginVault(service)
    let id = ["sample"]
    defer { try? vault.set(nil, for: id) }
    var sample = SavedLogin(
      id: id, label: "Test", refresh: "first", tasks: true, rooms: false, calendars: ["A", "B"],
      visible: false)
    try vault.set(sample, for: id)
    sample.refresh = "second"
    try vault.set(sample, for: id)
    let loaded = try LoginVault(service).read()
    guard loaded.count == 1, loaded.first?.refresh == "second",
      loaded.first?.calendars == ["A", "B"], loaded.first?.visible == false
    else { throw Failure("Recuperación del Llavero") }
    try vault.set(nil, for: id)
    guard try vault.read().isEmpty else { throw Failure("Desconexión del Llavero") }
    print("Llavero local · guardar, renovar, recuperar y eliminar OK")
  }
  guard token == "sample" else { throw Failure("OAuth no devolvió el token esperado") }
  let cancelled = DesktopLogin()
  do {
    _ = try await cancelled.authorize(clientID: client, secret: "", tasks: false) { url in
      precondition(!url.absoluteString.contains("tasks.readonly"))
      cancelled.cancel()
      return true
    }
    throw Failure("OAuth no se canceló")
  } catch is CancellationError {}
  print("OAuth Google · respuesta HTTP local, estado, prueba PKCE, permisos y cancelación OK")
}
