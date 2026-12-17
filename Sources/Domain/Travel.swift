// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct RoutePlan: Codable, Equatable {
  public let latitude: Double
  public let longitude: Double
  public let mode: String
  public init(latitude: Double, longitude: Double, mode: String) {
    self.latitude = latitude
    self.longitude = longitude
    self.mode = mode
  }
}

public struct RouteEstimate: Equatable {
  public let plan: RoutePlan
  public let minutes: Int
  public let date: Date
  public private(set) var urgent: Date?
  public init(plan: RoutePlan, minutes: Int, date: Date) {
    self.plan = plan
    self.minutes = min(1440, max(1, minutes))
    self.date = date
  }
  public func comparing(_ previous: RouteEstimate?, for row: Item) -> Self {
    var next = self
    guard row.activeRoute == plan, row.start > date, let leave = row.departure(self), leave <= date
    else { return next }
    if (row.departure(previous) ?? row.start) > date {
      next.urgent = date.addingTimeInterval(3)
    } else if previous?.plan == plan {
      next.urgent = previous?.urgent
    }
    return next
  }
}

extension Item {
  public var activeRoute: RoutePlan? {
    guard !done, !allDay, !hidden, remote == nil, identity == nil,
      let route = local.route, route.latitude == latitude, route.longitude == longitude,
      (-90...90).contains(route.latitude), (-180...180).contains(route.longitude)
    else { return nil }
    return route
  }
  public func journey(_ estimate: RouteEstimate? = nil) -> DateInterval? {
    let duration =
      estimate != nil && estimate?.plan == activeRoute ? estimate?.minutes ?? travel : travel
    guard !allDay, (1...1440).contains(duration) else { return nil }
    return DateInterval(start: start.addingTimeInterval(-Double(duration) * 60), end: start)
  }
  public func departure(_ estimate: RouteEstimate? = nil) -> Date? {
    guard let margin = local.departureMargin, (0...180).contains(margin),
      let trip = journey(estimate)
    else { return nil }
    return trip.start.addingTimeInterval(-Double(margin) * 60)
  }
}
