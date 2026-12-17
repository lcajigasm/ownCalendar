// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public enum Subscription {
  public static func delay(_ failures: Int) -> TimeInterval {
    min(3600, 60 * pow(2, Double(max(0, min(10, failures) - 1))))
  }
  public static func request(
    url: URL, user: String, password: String, etag: String?, modified: String?
  ) -> URLRequest {
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
    request.setValue(etag, forHTTPHeaderField: "If-None-Match")
    request.setValue(modified, forHTTPHeaderField: "If-Modified-Since")
    if !user.isEmpty {
      request.setValue(
        "Basic " + Data((user + ":" + password).utf8).base64EncodedString(),
        forHTTPHeaderField: "Authorization")
    }
    return request
  }
  public static func download(_ request: URLRequest, id: UUID, name: String) async throws -> (
    items: [Item], etag: String?, modified: String?, contents: Data
  )? {
    guard request.url?.scheme == "https" else { throw Failure("Usa HTTPS") }
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.urlCredentialStorage = nil
    config.httpShouldSetCookies = false
    let session = URLSession(configuration: config, delegate: RejectRedirect(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let (bytes, response) = try await session.bytes(for: request)
    guard let http = response as? HTTPURLResponse, [200, 304].contains(http.statusCode) else {
      throw Failure("El servidor no ha aceptado la consulta")
    }
    if http.statusCode == 304 { return nil }
    var data = Data()
    for try await byte in bytes {
      guard data.count < 10_000_000 else { throw Failure("Calendario demasiado grande") }
      data.append(byte)
    }
    let items = try materialize(data, id: id, name: name)
    return (
      items, http.value(forHTTPHeaderField: "ETag"),
      http.value(forHTTPHeaderField: "Last-Modified"),
      data
    )
  }

  public static func materialize(_ data: Data, id: UUID, name: String, origin: String = "ICS")
    throws -> [Item]
  {
    var local = Agenda()
    Exchange.merge(try Exchange.parse(String(decoding: data, as: UTF8.self)), into: &local)
    return local.items.map { entry in
      var row = entry
      row.identify(RemoteKey(origin, id.uuidString, name, row.uid), original: row.original)
      row.group = name
      row.alert = -1
      row.alarms = nil
      return row
    }
  }
}

public struct InterestCalendar: Identifiable {
  public let category: String
  public let name: String
  public let address: String
  public var id: String { address }
  public static let catalog = [
    InterestCalendar(
      category: "Festivos", name: "España",
      address: "https://calendars.icloud.com/holidays/es_es.ics"),
    InterestCalendar(
      category: "Festivos", name: "Inglaterra y Gales",
      address: "https://www.gov.uk/bank-holidays/england-and-wales.ics"),
    InterestCalendar(
      category: "Festivos", name: "Escocia",
      address: "https://www.gov.uk/bank-holidays/scotland.ics"),
    InterestCalendar(
      category: "Festivos", name: "Irlanda del Norte",
      address: "https://www.gov.uk/bank-holidays/northern-ireland.ics"),
    InterestCalendar(
      category: "Deportes", name: "Fórmula 1", address: "https://whenstherace.com/f1.ics"),
    InterestCalendar(
      category: "Astronomía", name: "Luna llena",
      address:
        "https://raw.githubusercontent.com/PanderMusubi/lunar-phase-calendar/master/GB/en/full-moon.ics"
    ),
  ]
}
