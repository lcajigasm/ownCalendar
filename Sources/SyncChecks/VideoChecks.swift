// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation
import Providers

private actor VideoStub {
  let provider: VideoProvider
  let start: String
  var id = "1234"
  var lost = false
  var operation: String?
  var posts = 0
  init(_ provider: VideoProvider, _ item: Item) {
    self.provider = provider
    start = item.start.ISO8601Format()
  }
  func reply(_ request: URLRequest) throws -> (Int, Data) {
    let endpoints: [VideoProvider: (String, String, String, String)] = [
      .zoom: (
        "https://api.zoom.us/v2/users/me/meetings", "https://api.zoom.us/v2/meetings/", "topic",
        "join_url"
      ),
      .webex: (
        "https://webexapis.com/v1/meetings", "https://webexapis.com/v1/meetings/", "title",
        "webLink"
      ),
      .teams: (
        "https://graph.microsoft.com/v1.0/me/onlineMeetings/createOrGet",
        "https://graph.microsoft.com/v1.0/me/onlineMeetings/", "subject", "joinWebUrl"
      ),
      .meet: (
        "https://www.googleapis.com/calendar/v3/calendars/primary/events?conferenceDataVersion=1",
        "https://www.googleapis.com/calendar/v3/calendars/primary/events/", "summary", "hangoutLink"
      ),
    ]
    let (create, base, title, link) = endpoints[provider]!
    let auth = request.value(forHTTPHeaderField: "Authorization")
    if auth == "Bearer expired" { return (401, Data()) }
    precondition(auth == "Bearer mock-secret")
    let method = request.httpMethod!
    let update = method == "PATCH" || method == "PUT"
    let path = request.url!.absoluteString
    if method == "POST" || update {
      let body = request.httpBody!
      precondition(!String(decoding: body, as: UTF8.self).contains("PRIVATE"))
      let json = try JSONSerialization.jsonObject(with: body) as! [String: Any]
      precondition(json[title] as? String == (update ? "Changed" : "Demo"))
      if method == "POST" {
        precondition(path == create)
        posts += 1
        if provider == .meet {
          id = json["id"] as! String
          precondition(json["conferenceData"] != nil)
        }
        if provider == .teams {
          let key = json["externalId"] as! String
          precondition(operation == nil || operation == key)
          operation = key
        }
        if !lost {
          lost = true
          throw URLError(.timedOut)
        }
      } else {
        precondition(method == (provider == .webex ? "PUT" : "PATCH"))
        precondition(path == base + id + (provider == .meet ? "?conferenceDataVersion=1" : ""))
        if provider == .zoom { return (204, Data()) }
      }
    } else {
      precondition(request.httpBody == nil)
      if path == base + "999" {
        return (200, Data(#"{"id":"999","topic":"Other","title":"Other"}"#.utf8))
      }
      precondition(path == base + id)
      if method == "DELETE" { return (204, Data()) }
      precondition(method == "GET")
    }
    var result: [String: Any] = [
      "id": id, title: "Demo", "start_time": start, "start": start, "start_url": "PRIVATE",
    ]
    if provider == .zoom { result["id"] = 1234 }
    if provider != .meet || operation != nil { result[link] = "https://example.org/join" }
    operation = operation ?? "ok"
    return (200, try JSONSerialization.data(withJSONObject: result))
  }
}

func verifyVideoMeetings() async throws {
  let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  for provider in VideoProvider.allCases {
    var item = Item("PRIVATE")
    item.local.videoTitle = "  Demo  "
    item.notes = "PRIVATE"
    item.guests = ["PRIVATE@example.org"]
    let account = UUID()
    let token = "mock-secret"
    let server = VideoStub(provider, item)
    let transport: MeetingStore.Transport = { try await server.reply($0) }
    let first = MeetingStore(file: file, transport: transport)
    do {
      _ = try await first.perform(
        .create, item: item, account: account, provider: provider, token: "expired")
      fatalError("Token caducado")
    } catch is Failure {}
    let empty = try await first.records()
    precondition(empty.isEmpty)
    do {
      _ = try await first.perform(
        .create, item: item, account: account, provider: provider, token: token)
      fatalError("Falta simular interrupción")
    } catch URLError.timedOut {}
    let second = MeetingStore(file: file, transport: transport)
    if provider == .zoom || provider == .webex {
      do {
        _ = try await second.perform(
          .create, item: item, account: account, provider: provider, token: token)
        fatalError("Alta duplicada")
      } catch is Failure {}
      do {
        _ = try await second.perform(
          .retrieve, item: item, account: account, provider: provider, token: token,
          recoveryID: "999")
        fatalError("Sala ajena")
      } catch is Failure {}
      _ = try await second.perform(
        .retrieve, item: item, account: account, provider: provider, token: token,
        recoveryID: "1234")
    } else {
      let retry = try await second.perform(
        .create, item: item, account: account, provider: provider, token: token)
      if provider == .meet { precondition(retry?.link == nil) }
    }
    let count = await server.posts
    precondition(count == (provider == .teams ? 2 : 1))
    let room = try await second.perform(
      .retrieve, item: item, account: account, provider: provider, token: token)
    precondition(room?.link == "https://example.org/join")
    item.conference = room?.link
    item.local.videoAccount = account
    let template = item.independentCopy(room: room)
    let restored = try JSONDecoder().decode(Item.self, from: JSONEncoder().encode(template))
    precondition(restored.meetingTitle == "Demo" && restored.local.videoAccount == account)
    precondition(restored.conference == nil && restored.id != item.id && restored.uid != item.uid)
    item.conference = "https://example.org/fixed"
    precondition(item.independentCopy(room: room).conference == item.conference)
    item.title = "Changed"
    item.local.videoTitle = "  "
    let updated = try await second.perform(
      .update, item: item, account: account, provider: provider, token: token)
    precondition(updated == room)
    let persisted = try String(contentsOf: file, encoding: .utf8)
    precondition(!persisted.contains("PRIVATE") && !persisted.contains(token))
    do {
      _ = try await second.perform(
        .cancel, item: item, account: UUID(), provider: provider, token: token)
      fatalError("Cuenta ajena")
    } catch is Failure {}
    _ = try await second.perform(
      .cancel, item: item, account: account, provider: provider, token: token)
    let remaining = try await second.records()
    precondition(remaining.isEmpty)
    print("Contrato simulado verificado", provider.rawValue)
  }
}
