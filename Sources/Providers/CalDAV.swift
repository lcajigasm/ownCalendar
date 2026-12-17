// SPDX-License-Identifier: MPL-2.0
import CryptoKit
import Domain
import Foundation

public struct DAVCollection: Identifiable {
  public let id: URL
  public let name: String
}

public struct DAVRevision: Codable {
  let etag: String
  let uid: String
}

public struct DAVSnapshot {
  public let items: [Item]
  public let revisions: [String: DAVRevision]
  public let fetched: Int
}

extension XMLNode {
  fileprivate func childrenNamed(_ name: String) -> [XMLNode] {
    (children ?? []).filter { $0.localName == name }
  }
  fileprivate func value(_ name: String) -> String? {
    childrenNamed(name).first?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

public actor CalDAV {
  private let root: URL
  private let user: String
  private let password: String
  private let session: URLSession
  public init(url: URL, user: String, password: String) throws {
    guard let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
      url.fragment == nil, url.query == nil,
      url.scheme == "https" || (url.scheme == "http" && host == "127.0.0.1")
    else { throw Failure("URL CalDAV no válida") }
    root = url
    self.user = user
    self.password = password
    let config = URLSessionConfiguration.ephemeral
    config.httpShouldSetCookies = false
    config.urlCache = nil
    config.urlCredentialStorage = nil
    session = URLSession(configuration: config, delegate: RejectRedirect(), delegateQueue: nil)
  }
  deinit { session.invalidateAndCancel() }

  private func resolve(_ href: String?, at base: URL) throws -> URL {
    guard let href, !href.isEmpty, let target = URL(string: href, relativeTo: base)?.absoluteURL,
      target.scheme == root.scheme, target.host == root.host, target.port == root.port,
      target.user == nil, target.password == nil, target.fragment == nil, target.query == nil
    else { throw Failure("Referencia fuera del servidor CalDAV") }
    return target
  }

  private func fetch(_ url: URL, depth: Int? = nil, limit: Int, expected: String? = nil)
    async throws -> (Data, String?)
  {
    var request = Subscription.request(
      url: url, user: user, password: password, etag: nil, modified: nil)
    // If-Match requires a strong validator. Never forward arbitrary XML as a header.
    if let expected, expected.utf8.count >= 2, expected.first == "\"", expected.last == "\"",
      expected.utf8.dropFirst().dropLast().allSatisfy({ $0 == 33 || (35...126).contains($0) })
    {
      request.setValue(expected, forHTTPHeaderField: "If-Match")
    }
    if let depth {
      request.httpMethod = "PROPFIND"
      request.setValue(String(depth), forHTTPHeaderField: "Depth")
      request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
      request.httpBody = Data(
        """
        <D:propfind xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
          <D:prop><D:current-user-principal/><C:calendar-home-set/><D:resourcetype/>
          <D:displayname/><D:getetag/></D:prop>
        </D:propfind>
        """.utf8)
    }
    let (stream, response) = try await session.bytes(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == (depth == nil ? 200 : 207)
    else { throw Failure("Consulta CalDAV rechazada") }
    let tag = http.value(forHTTPHeaderField: "ETag")
    if let expected, !expected.isEmpty, let tag, tag != expected {
      throw Failure("El recurso CalDAV cambió durante la descarga")
    }
    var data = Data()
    for try await byte in stream {
      guard data.count < limit else { throw Failure("Calendario demasiado grande") }
      data.append(byte)
    }
    return (data, tag)
  }

  private struct Entry {
    let url: URL
    let props: [XMLNode]
    func field(_ key: String) -> XMLNode? { props.first { $0.localName == key } }
    var isCalendar: Bool { field("resourcetype")?.childrenNamed("calendar").first != nil }
  }

  private func list(_ url: URL, depth: Int) async throws -> [Entry] {
    let (data, _) = try await fetch(url, depth: depth, limit: 8_000_000)
    guard let xml = String(data: data, encoding: .utf8), !xml.contains("<!DOCTYPE"),
      !xml.contains("<!ENTITY"), !xml.contains("\0")
    else { throw Failure("XML CalDAV no válido") }
    let document = try XMLDocument(xmlString: xml, options: [.nodeLoadExternalEntitiesNever])
    guard let node = document.rootElement(), node.localName == "multistatus", node.uri == "DAV:"
    else { throw Failure("Respuesta CalDAV incorrecta") }
    let rows = node.childrenNamed("response")
    guard !rows.isEmpty, rows.count <= 5001 else {
      throw Failure("Listado incompleto o demasiado grande")
    }
    return try rows.map { row in
      let props = row.childrenNamed("propstat").filter {
        $0.value("status")?.split(separator: " ").dropFirst().first == "200"
      }.flatMap { $0.childrenNamed("prop").first?.children ?? [] }
      guard !props.isEmpty else { throw Failure("Faltan propiedades CalDAV") }
      return Entry(url: try resolve(row.value("href"), at: url), props: props)
    }
  }

  public func discover() async throws -> [DAVCollection] {
    guard var current = try await list(root, depth: 0).first else {
      throw Failure("Servidor vacío")
    }
    var home = root
    if !current.isCalendar {
      if current.field("calendar-home-set") == nil,
        let href = current.field("current-user-principal")?.value("href")
      {
        let principal = try resolve(href, at: root)
        if let info = try await list(principal, depth: 0).first { current = info }
      }
      if let href = current.field("calendar-home-set")?.value("href") {
        home = try resolve(href, at: current.url)
      }
    }
    let entries = current.isCalendar ? [current] : try await list(home, depth: 1)
    let result = entries.filter(\.isCalendar).map {
      DAVCollection(
        id: $0.url, name: $0.field("displayname")?.stringValue ?? $0.url.lastPathComponent)
    }
    guard !result.isEmpty else { throw Failure("No se encontraron colecciones CalDAV") }
    return result
  }

  public func read(
    id: UUID, name: String, previous: [Item] = [], revisions: [String: DAVRevision] = [:]
  ) async throws -> DAVSnapshot {
    let entries = try await list(root, depth: 1)
    guard let container = entries.first(where: { $0.isCalendar && $0.url.path == root.path }) else {
      throw Failure("Selecciona una colección CalDAV")
    }
    let cached = Dictionary(grouping: previous, by: \.uid)
    var next = [String: DAVRevision]()
    var items = [Item]()
    var seen = Set<String>()
    var budget = 20_000_000
    var fetched = 0
    for entry in entries where entry.url != container.url {
      if entry.field("resourcetype")?.childrenNamed("collection").first != nil { continue }
      guard
        entry.url.deletingLastPathComponent().standardized.path == container.url.standardized.path
      else { throw Failure("Recurso fuera de la colección") }
      let key = Data(SHA256.hash(data: Data(entry.url.absoluteString.utf8))).base64EncodedString()
      let tag = entry.field("getetag")?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
      if let old = revisions[key], old.etag == tag, let existing = cached[old.uid],
        seen.insert(old.uid).inserted
      {
        items += existing
        next[key] = old
        continue
      }
      let (data, etag) = try await fetch(entry.url, limit: budget, expected: tag)
      budget -= data.count
      fetched += 1
      let rows = try Subscription.materialize(data, id: id, name: name, origin: "CalDAV")
      guard let uid = rows.first?.uid, rows.allSatisfy({ $0.uid == uid }), seen.insert(uid).inserted
      else { throw Failure("UID CalDAV inválido o duplicado") }
      items += rows
      if let etag, etag == tag, !etag.isEmpty { next[key] = DAVRevision(etag: etag, uid: uid) }
    }
    return DAVSnapshot(items: items, revisions: next, fetched: fetched)
  }
}
