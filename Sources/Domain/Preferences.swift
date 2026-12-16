import Foundation

public struct Preferences: Codable, Equatable {
  public var days = 7, weeks = 0, quarterWeeks = 0, firstWeekday = Calendar.current.firstWeekday
  public var mobile = false, weekends = true, numbers = false
  public var theme = "Sistema", region = "", size = 13, density = 5, accent = "Azul"
  public var showEnd = false, showBadges = true, declined = true, combine = false, dock = false
  public var calendar: Calendar {
    var value = Calendar.current
    value.firstWeekday = firstWeekday
    return value
  }
  public init() {}
  public func visible(_ items: [Item]) -> [Item] {
    var seen = Set<String>()
    return items.filter { item in
      guard declined || item.status?.lowercased() != "rechazado" else { return false }
      return !combine || seen.insert(Self.matchKey(item)).inserted
    }
  }
  public static func matchKey(_ item: Item) -> String {
    [
      item.title, String(item.start.timeIntervalSince1970), String(item.end.timeIntervalSince1970),
      String(item.task), item.place,
    ].joined(separator: "\u{1f}")
  }
}
