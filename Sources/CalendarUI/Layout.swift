// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct Placement: Identifiable {
  public let row: Item
  public let lane: Int
  public var lanes: Int
  public var id: String { row.key }
  public static func layout(_ rows: [Item], in range: Range<Date>) -> [Placement] {
    let ordered = rows.filter {
      !$0.allDay && $0.start < range.upperBound && $0.end > range.lowerBound
    }.sorted { $0.start < $1.start }
    var result: [Placement] = []
    var ends: [Date] = []
    var start = 0
    func finish() {
      for i in start..<result.count { result[i].lanes = ends.count }
      start = result.count
      ends = []
    }
    for item in ordered {
      if ends.allSatisfy({ $0 <= item.start }) { finish() }
      let index = ends.firstIndex(where: { $0 <= item.start }) ?? ends.count
      if index == ends.count { ends.append(item.end) } else { ends[index] = item.end }
      result.append(Placement(row: item, lane: index, lanes: 1))
    }
    finish()
    return result
  }
}
