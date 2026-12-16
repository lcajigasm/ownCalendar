import Domain
import Foundation

public struct OriginError: LocalizedError {
  public let status: Int
  public let delay: TimeInterval
  public var errorDescription: String? {
    switch status {
    case 401: return "Renueva la clave de acceso"
    case 409: return "Revisión remota modificada"
    case 410: return "Cursor caducado"
    case 413: return "Elemento demasiado grande"
    case 429: return "Cuota temporal agotada"
    default: return "Error del servidor (\(status))"
    }
  }
}
private final class RejectRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
public actor SyncOrigin {
  private let url: URL
  private let key: String
  private let session: URLSession
  private var token: String?
  private var account: UUID?
  public init(url: URL, key: String) throws {
    guard let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
      url.query == nil, url.fragment == nil,
      url.scheme == "https" || (url.scheme == "http" && host == "127.0.0.1"), !key.isEmpty,
      !key.contains(where: { $0.isWhitespace })
    else { throw Failure("Usa HTTPS o 127.0.0.1 y una clave válida") }
    self.url = url
    self.key = key
    let config = URLSessionConfiguration.ephemeral
    config.httpShouldSetCookies = false
    config.urlCache = nil
    config.timeoutIntervalForRequest = 25
    session = URLSession(configuration: config, delegate: RejectRedirect(), delegateQueue: nil)
  }
  deinit { session.invalidateAndCancel() }
  private func post(_ path: String, key: String, body: Data) async throws -> Data {
    var request = URLRequest(url: url.appendingPathComponent(path))
    request.httpMethod = "POST"
    request.httpBody = body
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    let (stream, response) = try await session.bytes(for: request)
    guard let http = response as? HTTPURLResponse else { throw Failure("Respuesta no válida") }
    guard http.statusCode == 200 else {
      throw OriginError(
        status: http.statusCode,
        delay: Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 0)
    }
    var data = Data()
    for try await byte in stream {
      guard data.count < 3_000_000 else { throw Failure("Página demasiado grande") }
      data.append(byte)
    }
    return data
  }
  public func authorize() async throws -> UUID {
    struct Session: Decodable { let account: UUID, token: String }
    let data = try await post("session", key: key, body: Data("{}".utf8))
    let result = try JSONDecoder().decode(Session.self, from: data)
    guard account == nil || account == result.account else {
      throw Failure("La cuenta ha cambiado")
    }
    account = result.account
    token = result.token
    return result.account
  }
  private func send(_ path: String, body: Data, expected: UUID) async throws -> Data {
    if token == nil { _ = try await authorize() }
    guard account == expected, let token else { throw Failure("Cuenta distinta de la vinculada") }
    do { return try await post(path, key: token, body: body) } catch let error as OriginError
      where error.status == 401
    {
      guard try await authorize() == expected, let refreshed = self.token else { throw error }
      return try await post(path, key: refreshed, body: body)
    }
  }
  public func watch(account: UUID, cursor: Int) async throws -> Bool {
    let data = try await send(
      "watch", body: JSONEncoder().encode(["cursor": cursor]), expected: account)
    guard let latest = try JSONDecoder().decode([String: Int].self, from: data)["cursor"] else {
      throw Failure("Aviso no válido")
    }
    return latest != cursor
  }
  public func changes(account: UUID, cursor: Int) async throws -> Data {
    try await send("changes", body: JSONEncoder().encode(["cursor": cursor]), expected: account)
  }
  public func write(account: UUID, object: UUID, operation: UUID, expected: Int, payload: Data?)
    async throws -> Int
  {
    let body: [String: Any] = [
      "object": object.uuidString, "operation": operation.uuidString, "expected": expected,
      "payload": payload.map { $0.base64EncodedString() as Any } ?? NSNull(),
    ]
    let data = try await send(
      "write", body: JSONSerialization.data(withJSONObject: body), expected: account)
    guard let seq = try JSONDecoder().decode([String: Int].self, from: data)["seq"], seq > expected
    else { throw Failure("Revisión no válida") }
    return seq
  }
}

extension SyncOrigin {
  public func publishBusy(_ rows: [Item], range: Range<Date>, padding: Int) async throws -> Int {
    struct Source: Decodable { let revision: Int }
    let current = try await post("api/resource", key: key, body: Data("{}".utf8))
    let source = try JSONDecoder().decode(Source.self, from: current)
    guard (0...1440).contains(padding) else { throw Failure("Margen no válido") }
    let busy = rows.filter { !$0.task && $0.busy }.compactMap { row -> [Int]? in
      let start = max(
        range.lowerBound, row.start.addingTimeInterval(-60 * (Double(row.travel) + Double(padding)))
      )
      let end = min(range.upperBound, row.end.addingTimeInterval(60 * Double(padding)))
      guard start < end else { return nil }
      return [Int(floor(start.timeIntervalSince1970)), Int(ceil(end.timeIntervalSince1970))]
    }
    let payload: [String: Any] = [
      "revision": source.revision, "ttl": 3600, "busy": busy,
      "coverage": [
        Int(range.lowerBound.timeIntervalSince1970), Int(range.upperBound.timeIntervalSince1970),
      ],
    ]
    let response = try await post(
      "api/resource", key: key, body: JSONSerialization.data(withJSONObject: payload))
    let receipt = try JSONDecoder().decode(Source.self, from: response)
    guard receipt.revision == source.revision + 1 else { throw Failure("Revisión inesperada") }
    return receipt.revision
  }
}
