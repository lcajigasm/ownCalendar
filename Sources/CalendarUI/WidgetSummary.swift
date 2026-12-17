// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct WidgetSnapshot: Codable {
  /// Invalidating the last snapshot prevents a recovery session from publishing outdated titles.
  public static func publish(_ agenda: Agenda?, in folder: URL, now: Date) throws -> Bool {
    let file = folder.appending(path: "summary.json")
    guard let agenda else {
      guard FileManager.default.fileExists(atPath: file.path) else { return false }
      guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
        throw Failure("Archivo de widget incorrecto")
      }
      try FileManager.default.removeItem(at: file)
      return true
    }
    let data = try agenda.widgetData(now: now)
    guard (try? Data(contentsOf: file)) != data else { return false }
    try data.write(to: file, options: .atomic)
    return true
  }

  public struct Option: Codable {
    public let id: UUID
    public let name: String
  }
  public struct Summary: Codable {
    public let id: String?, title: String, group: String, start: Date, end: Date, task: Bool,
      meeting: Bool
    public let sets: [UUID]
  }
  public let version: Int
  public let options: [Option]
  public let items: [Summary]
}
extension Agenda {
  public func widgetData(now: Date) throws -> Data {
    let sets = (calendarSets ?? []).filter { !$0.filter.hasPrefix("fts:") }
    let options = sets.map { WidgetSnapshot.Option(id: $0.id, name: $0.name) }
    let rows = rows(now..<now.addingTimeInterval(7 * 86400)).filter {
      $0.start < $0.end && !$0.hidden && !$0.done && $0.remote == nil && $0.status != "DECLINED"
        && $0.status != "CANCELLED"
    }
    var privateTimes = Set<DateInterval>()
    var items = [WidgetSnapshot.Summary]()
    for row in rows {
      if items.count == 200 { break }
      if row.confidential
        && !privateTimes.insert(DateInterval(start: row.start, end: row.end)).inserted
      {
        continue
      }
      let meeting =
        !row.task && !row.allDay && !row.confidential
        && (row.conference?.isEmpty == false || row.guests?.isEmpty == false
          || row.participants?.isEmpty == false || CallDetails(row).url != nil)
      items.append(
        WidgetSnapshot.Summary(
          id: row.confidential ? nil : row.id.uuidString,
          title: row.confidential ? "Ocupado" : row.title,
          group: row.confidential ? "" : row.group, start: row.start, end: row.end,
          task: !row.confidential && row.task,
          meeting: meeting, sets: row.confidential ? [] : sets.filter { $0.includes(row) }.map(\.id)
        ))
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(WidgetSnapshot(version: 2, options: options, items: items))
  }
}
