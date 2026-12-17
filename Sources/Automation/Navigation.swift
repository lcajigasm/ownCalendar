// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public enum Navigation: Equatable {
  case draft(String)
  case search(String)
  case day(Date)
  case item(UUID)
  case subscription(URL)
  case calendar(URL)
  public init(_ url: URL) throws {
    let invalid = Failure("Enlace de calendario no admitido")
    guard url.absoluteString.utf8.count <= 8192,
      let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.user == nil,
      parts.password == nil, parts.fragment == nil
    else { throw invalid }
    if url.isFileURL && url.pathExtension.lowercased() == "ics" {
      self = .calendar(url)
      return
    }
    if parts.scheme == "webcal", parts.host != nil {
      self = .subscription(url)
      return
    }
    guard parts.scheme == "owncalendar", parts.port == nil, parts.path.isEmpty,
      let params = parts.queryItems, params.count == 1, let value = params.first?.value,
      !value.isEmpty, value.count <= 2048,
      !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    else { throw invalid }
    switch (parts.host, params[0].name) {
    case ("new", "text"): self = .draft(value)
    case ("search", "q"): self = .search(value)
    case ("item", "id"):
      guard let id = UUID(uuidString: value) else { throw invalid }
      self = .item(id)
    case ("day", "date"):
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.dateFormat = "yyyy-MM-dd"
      guard let d = formatter.date(from: value), formatter.string(from: d) == value else {
        throw invalid
      }
      self = .day(d)
    default: throw invalid
    }
  }
}
