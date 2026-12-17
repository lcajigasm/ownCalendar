// SPDX-License-Identifier: MPL-2.0
import Foundation

public struct Window: Equatable {
  public var start: Date
  public var end: Date
  public init(_ start: Date, _ end: Date) {
    self.start = start
    self.end = end
  }
}
public func openings(
  in range: Range<Date>, busy: [Item], minutes: Int, padding: Int, calendar: Calendar = .current,
  work: Range<Int> = 9..<18
) -> [Window] {
  guard (1...1440).contains(minutes), (0...1440).contains(padding), work.lowerBound >= 0,
    work.upperBound <= 24
  else { return [] }
  let buffer = TimeInterval(padding * 60)
  let blocked = busy.filter { !$0.task && $0.busy }.map {
    Window(
      $0.start.addingTimeInterval(-Double($0.travel) * 60 - buffer),
      $0.end.addingTimeInterval(buffer))
  }
  var result: [Window] = []
  var day = calendar.startOfDay(for: range.lowerBound)
  while day < range.upperBound {
    guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
    if !calendar.isDateInWeekend(day),
      var start = calendar.date(bySettingHour: work.lowerBound, minute: 0, second: 0, of: day)
    {
      let stop =
        work.upperBound == 24
        ? next
        : calendar.date(bySettingHour: work.upperBound, minute: 0, second: 0, of: day) ?? next
      while start < stop {
        let end = start.addingTimeInterval(Double(minutes * 60))
        if start >= range.lowerBound && end <= min(stop, range.upperBound)
          && !blocked.contains(where: { $0.start < end && $0.end > start })
        {
          result.append(Window(start, end))
        }
        start = start.addingTimeInterval(900)
      }
    }
    day = next
  }
  return result
}
