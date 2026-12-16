import Domain
import Foundation

public struct WidgetSnapshot: Codable {
  public struct Option: Codable {
    public let id: UUID
    public let name: String
  }
  public struct Summary: Codable {
    public let id: String, title: String, group: String, start: Date, end: Date, task: Bool,
      meeting: Bool
    public let sets: [UUID]
  }
  public let options: [Option]
  public let items: [Summary]
}
extension Agenda {
  public func widgetData(now: Date) throws -> Data {
    let sets = (calendarSets ?? []).filter { !$0.filter.hasPrefix("fts:") }
    let options = sets.map { WidgetSnapshot.Option(id: $0.id, name: $0.name) }
    let rows = rows(now..<now.addingTimeInterval(7 * 86400)).filter {
      !$0.hidden && !$0.done && $0.remote == nil && $0.status != "DECLINED"
        && $0.status != "CANCELLED"
    }
    let items = rows.prefix(200).map { row in
      let meeting =
        !row.task && !row.allDay && !row.confidential
        && (row.conference?.isEmpty == false || row.guests?.isEmpty == false
          || row.participants?.isEmpty == false || CallDetails(row).url != nil)
      return WidgetSnapshot.Summary(
        id: row.id.uuidString, title: row.confidential ? "Ocupado" : row.title,
        group: row.confidential ? "" : row.group, start: row.start, end: row.end, task: row.task,
        meeting: meeting, sets: row.confidential ? [] : sets.filter { $0.includes(row) }.map(\.id))
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(WidgetSnapshot(options: options, items: items))
  }
}
