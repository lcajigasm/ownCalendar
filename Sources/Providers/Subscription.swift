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
  public static func materialize(_ data: Data, id: UUID, name: String) throws -> [Item] {
    var local = Agenda()
    Exchange.merge(try Exchange.parse(String(decoding: data, as: UTF8.self)), into: &local)
    return local.items.map { entry in
      var row = entry
      row.identify(RemoteKey("ICS", id.uuidString, name, row.uid), original: row.original)
      row.group = name
      row.alert = -1
      row.alarms = nil
      return row
    }
  }
}
