// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct Preferences: Codable, Equatable {
  public enum Clock: String, Codable { case twelve, twentyFour }
  public var clock: Clock?
  public var days = 7, weeks = 0, quarterWeeks = 0, firstWeekday = Calendar.current.firstWeekday
  public var mobile = false, weekends = true, numbers = false
  public var theme = "Sistema", region = "", size = 13, density = 5, accent = "Azul"
  public var showEnd = false, showBadges = true, declined = true, combine = false, dock = false
  public var calendar: Calendar {
    var value = Calendar.current
    if !region.isEmpty { value.locale = Locale(identifier: region) }
    value.firstWeekday = firstWeekday
    return value
  }
  public init() {}
  public func visible(_ items: [Item]) -> [Item] {
    let allowed = items.filter { declined || $0.status?.lowercased() != "rechazado" }
    guard combine else { return allowed }
    var positions: [String: Int] = [:]
    var visible: [Item] = []
    for item in allowed {
      let key = Self.matchKey(item)
      if let index = positions[key] {
        if visible[index].remote != nil && item.remote == nil { visible[index] = item }
      } else {
        positions[key] = visible.count
        visible.append(item)
      }
    }
    return visible
  }
  public static func matchKey(_ item: Item) -> String {
    [
      item.title, String(item.start.timeIntervalSince1970), String(item.end.timeIntervalSince1970),
      String(item.task), item.place,
    ].joined(separator: "\u{1f}")
  }
}
