import Domain
import Foundation

extension Agenda {
  public func widgetData(now: Date) throws -> Data {
    struct Summary: Encodable {
      let id: String, title: String, group: String, start: Date, end: Date, task: Bool
    }
    let rows = rows(now..<now.addingTimeInterval(7 * 86400)).filter {
      !$0.hidden && !$0.done && $0.remote == nil
    }
    return try JSONEncoder().encode(
      rows.prefix(200).map { row in
        Summary(
          id: row.id.uuidString, title: row.confidential ? "Ocupado" : row.title,
          group: row.confidential ? "" : row.group, start: row.start, end: row.end, task: row.task)
      })
  }
}
