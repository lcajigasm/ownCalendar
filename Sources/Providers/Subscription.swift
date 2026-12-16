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
