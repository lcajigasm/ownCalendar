// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public enum Dimension: String, CaseIterable {
  case group = "Calendario"
  case tag = "Etiqueta"
  case client = "Cliente"
}
public struct ReportLine: Identifiable {
  public var id: String
  public var total: Int
  public var occupied: Int
}
public func report(
  _ rows: [Item], range: Range<Date>, by dimension: Dimension, travel: Bool, allDay: Bool
) -> [ReportLine] {
  var groups: [String: [Item]] = [:]
  for var row in rows where !row.task && row.busy && (allDay || !row.allDay) {
    let tags = Set(
      row.tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter {
        !$0.isEmpty
      })
    let keys: Set<String>
    switch dimension {
    case .group: keys = [row.group]
    case .tag: keys = tags
    case .client:
      keys = Set(
        tags.filter { $0.lowercased().hasPrefix("cliente=") }.map { String($0.dropFirst(8)) })
    }
    row.allDay = false
    if travel { row.start = row.start.addingTimeInterval(-Double(row.travel) * 60) }
    for key in keys.isEmpty ? ["Sin asignar"] : keys { groups[key, default: []].append(row) }
  }
  return groups.keys.sorted().map { key in
    let stats = durations(groups[key] ?? [], in: range)
    return ReportLine(id: key, total: stats.total, occupied: stats.occupied)
  }
}
