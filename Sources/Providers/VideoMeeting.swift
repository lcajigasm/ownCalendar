// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

extension Item {
  public var meetingTitle: String {
    let custom = local.videoTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return custom.isEmpty ? title : custom
  }

  public func independentCopy(room: VideoMeeting?) -> Item {
    var copy = self
    if room?.event == id && room?.link == conference { copy.conference = nil }
    copy.id = UUID()
    copy.uid = UUID().uuidString
    copy.remote = nil
    copy.identity = nil
    copy.original = nil
    copy.successor = nil
    copy.excluded = []
    return copy
  }
}

public enum VideoProvider: String, Codable, CaseIterable {
  case zoom = "Zoom"
  case teams = "Teams"
  case webex = "Webex"
  case meet = "Google Meet"

  public var base: URL {
    switch self {
    case .zoom: return URL(string: "https://api.zoom.us/v2/")!
    case .teams: return URL(string: "https://graph.microsoft.com/v1.0/me/onlineMeetings")!
    case .webex: return URL(string: "https://webexapis.com/v1/meetings")!
    case .meet:
      return URL(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events")!
    }
  }

  private func endpoint(_ id: String?) throws -> URL {
    guard let id else {
      switch self {
      case .zoom: return base.appending(path: "users/me/meetings")
      case .teams: return base.appending(path: "createOrGet")
      case .webex: return base
      case .meet:
        return base.appending(queryItems: [URLQueryItem(name: "conferenceDataVersion", value: "1")])
      }
    }
    guard !id.isEmpty, id.count <= 2048, id != ".", id != "..",
      !id.contains(where: { $0.isWhitespace || $0.isNewline }),
      let encoded = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
      let url = URL(string: base.absoluteString + (self == .zoom ? "meetings/" : "/") + encoded)
    else { throw Failure("Identificador de reunión incorrecto") }
    return url
  }

  public func request(_ action: VideoAction, token: String, item: Item, meeting: VideoMeeting)
    throws -> URLRequest
  {
    guard !token.isEmpty, !token.contains(where: { $0.isWhitespace || $0.isNewline }),
      meeting.provider == self, meeting.event == item.id
    else { throw Failure("Cuenta o cita incorrecta") }
    let create = action == .create
    guard create == (meeting.remoteID == nil) else { throw Failure("Estado de reunión incorrecto") }
    var url = try endpoint(meeting.remoteID)
    if self == .meet && action == .update {
      url = url.appending(queryItems: [URLQueryItem(name: "conferenceDataVersion", value: "1")])
    }
    var req = URLRequest(url: url)
    req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    if action == .cancel {
      req.httpMethod = "DELETE"
      return req
    }
    if action == .retrieve {
      req.httpMethod = "GET"
      return req
    }
    guard !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      item.end > item.start, !item.task, !item.allDay, item.frequency == .once,
      item.original == nil,
      item.remote == nil, item.identity == nil
    else { throw Failure("Selecciona una cita local individual con horario") }
    req.httpMethod = create ? "POST" : self == .webex ? "PUT" : "PATCH"
    let start = item.start.ISO8601Format()
    let end = item.end.ISO8601Format()
    var fields: [String: Any]
    switch self {
    case .zoom:
      fields = [
        "topic": item.meetingTitle, "start_time": start,
        "duration": Int(ceil(item.end.timeIntervalSince(item.start) / 60)), "timezone": "UTC",
      ]
      if create { fields["type"] = 2 }
    case .teams:
      fields = ["subject": item.meetingTitle, "startDateTime": start, "endDateTime": end]
      if create { fields["externalId"] = meeting.operation }
    case .webex:
      fields = ["title": item.meetingTitle, "start": start, "end": end, "timezone": "UTC"]
    case .meet:
      fields = [
        "summary": item.meetingTitle, "start": ["dateTime": start], "end": ["dateTime": end],
      ]
      if create {
        fields["id"] = meeting.operation
        fields["conferenceData"] = [
          "createRequest": [
            "requestId": meeting.operation,
            "conferenceSolutionKey": ["type": "hangoutsMeet"],
          ] as [String: Any]
        ]
      }
    }
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = try JSONSerialization.data(withJSONObject: fields)
    return req
  }
}

public enum VideoAction { case create, retrieve, update, cancel }

public struct VideoMeeting: Codable, Equatable {
  public let event: UUID
  public let account: UUID
  public let provider: VideoProvider
  public let operation: String
  public var remoteID: String?
  public var link: String?
  public init(event: UUID, account: UUID, provider: VideoProvider) {
    self.event = event
    self.account = account
    self.provider = provider
    operation = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
  }
}

private final class VideoRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

public actor MeetingStore {
  public typealias Transport = @Sendable (URLRequest) async throws -> (Int, Data)
  private let file: URL
  private let transport: Transport
  private var running = Set<UUID>()
  public init(file: URL, transport: Transport? = nil) {
    self.file = file
    self.transport =
      transport ?? { request in
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 30
        let session = URLSession(
          configuration: config, delegate: VideoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else {
          throw Failure("Respuesta no válida")
        }
        var data = Data()
        for try await byte in bytes {
          guard data.count < 2_000_000 else { throw Failure("Respuesta demasiado grande") }
          data.append(byte)
        }
        return (response.statusCode, data)
      }
  }
  public func records() throws -> [UUID: VideoMeeting] {
    guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
    return try JSONDecoder().decode([UUID: VideoMeeting].self, from: Data(contentsOf: file))
  }
  private func save(_ record: VideoMeeting, remove: Bool = false) throws {
    var all = try records()
    all[record.event] = remove ? nil : record
    try JSONEncoder().encode(all).write(to: file, options: .atomic)
  }
  public func forgetPending(_ event: UUID) throws {
    guard !running.contains(event), let record = try records()[event], record.remoteID == nil
    else { throw Failure("No hay alta pendiente") }
    try save(record, remove: true)
  }
  public func perform(
    _ action: VideoAction, item: Item, account: UUID, provider: VideoProvider,
    token: String, recoveryID: String = ""
  ) async throws -> VideoMeeting? {
    guard running.insert(item.id).inserted else { throw Failure("Operación en curso") }
    defer { running.remove(item.id) }
    let prior = try records()[item.id]
    var record = prior ?? VideoMeeting(event: item.id, account: account, provider: provider)
    guard record.account == account, record.provider == provider else {
      throw Failure("Usa la cuenta original para gestionar la sala")
    }
    var operation = action
    if action == .create && prior != nil {
      guard record.remoteID == nil else { throw Failure("Esta cita ya tiene sala") }
      switch provider {
      case .teams: break  // createOrGet reuses the saved external ID.
      case .meet:
        record.remoteID = record.operation
        operation = .retrieve
      case .zoom, .webex:
        throw Failure("Comprueba el alta anterior e introduce el ID remoto para recuperarla")
      }
    }
    if action == .retrieve && prior != nil && record.remoteID == nil {
      record.remoteID = provider == .meet ? record.operation : recoveryID
    }
    let request = try provider.request(operation, token: token, item: item, meeting: record)
    // Commit the attempt before sending anything. An interrupted POST is never blindly repeated.
    if prior == nil { try save(record) }
    let (status, data) = try await transport(request)
    guard (200...299).contains(status) else {
      if prior == nil && [400, 401, 403, 422].contains(status) { try save(record, remove: true) }
      throw Failure("El proveedor respondió HTTP \(status). Comprueba la cuenta y los permisos.")
    }
    if operation == .cancel {
      try save(record, remove: true)
      return nil
    }
    if operation == .update && data.isEmpty { return record }
    guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw Failure("Faltan datos de la reunión")
    }
    let number = result["id"] as? NSNumber
    guard let id = (result["id"] as? String) ?? number?.stringValue, !id.isEmpty,
      record.remoteID == nil || record.remoteID == id, provider != .meet || id == record.operation
    else { throw Failure("El identificador recibido no coincide") }
    if operation == .retrieve && prior?.remoteID == nil && (provider == .zoom || provider == .webex)
    {
      let title = result[provider == .zoom ? "topic" : "title"] as? String
      let start = result[provider == .zoom ? "start_time" : "start"] as? String
      let parser = ISO8601DateFormatter()
      parser.formatOptions.insert(.withFractionalSeconds)
      guard title == item.meetingTitle, let start,
        let date = ISO8601DateFormatter().date(from: start) ?? parser.date(from: start),
        abs(date.timeIntervalSince(item.start)) < 60
      else {
        throw Failure("El título o el horario no coinciden con la cita")
      }
    }
    record.remoteID = id
    let field: String
    switch provider {
    case .zoom: field = "join_url"
    case .teams: field = "joinWebUrl"
    case .webex: field = "webLink"
    case .meet: field = "hangoutLink"
    }
    if let raw = result[field] as? String, let url = URL(string: raw),
      url.scheme == "https", url.host != nil, url.user == nil, url.password == nil
    {
      record.link = raw
    }
    try save(record)
    return record
  }
}
