import CryptoKit
import Domain
import Foundation
import Network

/// One browser authorization attempt. No tokens or callback URLs are written to disk.
@MainActor public final class GoogleLogin {
  private var listener: NWListener?
  private var waiting: CheckedContinuation<String, Error>?
  private var deadline: Task<Void, Never>?
  private var connections = [UUID: NWConnection]()
  private var redirect = ""
  private let nonce = UUID().uuidString
  private let verifier = UUID().uuidString + UUID().uuidString
  private var used = false
  public init() {}

  public func cancel() { finish(.failure(CancellationError())) }
  private func finish(_ result: Result<String, Error>) {
    deadline?.cancel()
    deadline = nil
    listener?.cancel()
    listener = nil
    for connection in connections.values { connection.cancel() }
    connections.removeAll()
    waiting?.resume(with: result)
    waiting = nil
  }

  private func accept(_ connection: NWConnection) {
    guard waiting != nil, connections.count < 8 else {
      connection.cancel()
      return
    }
    let id = UUID()
    connections[id] = connection
    connection.start(queue: .main)
    receive(connection, id, Data())
    Task { [weak self] in
      try? await Task.sleep(for: .seconds(5))
      self?.connections.removeValue(forKey: id)?.cancel()
    }
  }

  private func receive(_ connection: NWConnection, _ id: UUID, _ previous: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) {
      [weak self] data, _, done, error in
      Task { @MainActor in
        guard let self, self.connections[id] != nil else { return }
        var bytes = previous
        if let data { bytes.append(data) }
        guard bytes.count <= 16384, error == nil, !bytes.isEmpty else {
          self.connections.removeValue(forKey: id)?.cancel()
          return
        }
        let text = String(decoding: bytes, as: UTF8.self)
        if !done && !text.contains("\r\n\r\n") {
          self.receive(connection, id, bytes)
          return
        }
        let result = self.parse(text)
        let status = result == nil ? "400 Bad Request" : "200 OK"
        let body =
          result == nil ? "Invalid request" : "Vuelve a ownCalendar. Ya puedes cerrar esta pestaña."
        let reply =
          "HTTP/1.1 \(status)\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n"
          + body
        self.connections.removeValue(forKey: id)
        connection.send(
          content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
        if let result { self.finish(result) }
      }
    }
  }

  private func parse(_ text: String) -> Result<String, Error>? {
    let lines = text.components(separatedBy: "\r\n")
    let request = lines[0].split(separator: " ")
    guard let port = listener?.port, request.count == 3, request[0] == "GET",
      request[1].hasPrefix("/?"),
      lines.dropFirst().filter({ $0.lowercased().hasPrefix("host:") }).map({ $0.lowercased() }) == [
        "host: 127.0.0.1:\(port.rawValue)"
      ],
      let query = URLComponents(string: String(request[1]))?.queryItems
    else { return nil }
    func field(_ key: String) -> String? {
      let fields = query.filter { $0.name == key }
      return fields.count == 1 ? fields[0].value : nil
    }
    guard field("state") == nonce else { return nil }
    if field("error") != nil { return .failure(GoogleError.denied) }
    guard let code = field("code"), !code.isEmpty else { return nil }
    return .success(code)
  }

  public func authorize(
    clientID: String, secret: String, tasks: Bool, transport: GoogleClient.Send? = nil,
    open: @escaping @MainActor (URL) -> Bool
  ) async throws -> String {
    guard !used, clientID.hasSuffix(".apps.googleusercontent.com"),
      !clientID.contains(where: { $0.isWhitespace })
    else { throw Failure("ID de cliente de escritorio no válido") }
    used = true
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let server = try NWListener(using: parameters)
    listener = server
    server.newConnectionHandler = { [weak self] connection in
      Task { @MainActor in self?.accept(connection) }
    }
    let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
    server.stateUpdateHandler = { [weak self] status in
      Task { @MainActor in
        guard let self, self.waiting != nil else { return }
        switch status {
        case .ready:
          guard let port = self.listener?.port else {
            self.cancel()
            return
          }
          self.redirect = "http://127.0.0.1:\(port.rawValue)/"
          var url = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
          let scope =
            "https://www.googleapis.com/auth/calendar.readonly"
            + (tasks ? " https://www.googleapis.com/auth/tasks.readonly" : "")
          let fields = [
            "client_id": clientID, "redirect_uri": self.redirect, "response_type": "code",
            "scope": scope, "state": self.nonce, "code_challenge": challenge,
            "code_challenge_method": "S256", "prompt": "select_account",
          ]
          url.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
          guard let address = url.url, open(address) else {
            self.finish(.failure(Failure("No se pudo abrir el navegador")))
            return
          }
        case .failed, .waiting: self.finish(.failure(Failure("No se pudo abrir el puerto local")))
        default: break
        }
      }
    }
    let code = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        waiting = continuation
        deadline = Task { [weak self] in
          do { try await Task.sleep(for: .seconds(180)) } catch { return }
          self?.finish(.failure(Failure("Se agotó el tiempo de autorización")))
        }
        server.start(queue: .main)
      }
    } onCancel: {
      Task { @MainActor in self.cancel() }
    }
    try Task.checkCancellation()
    var request = URLRequest(
      url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 30)
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    var fields = [
      "client_id": clientID, "redirect_uri": redirect, "code": code, "code_verifier": verifier,
      "grant_type": "authorization_code",
    ]
    if !secret.isEmpty { fields["client_secret"] = secret }
    request.httpBody = Data(
      fields.map {
        $0.key + "=" + $0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
      }.joined(separator: "&").utf8)
    let (status, response) = try await (transport ?? GoogleClient.network)(request)
    struct Token: Decodable { let accessToken: String }
    guard status == 200 else {
      throw Failure("Google rechazó el intercambio OAuth. Comprueba el cliente de escritorio.")
    }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(Token.self, from: response).accessToken
  }
}
