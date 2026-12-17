// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

/// Only explicitly selected local calendars can supply results to system services.
public struct IntentAccess {
  public let groups: Set<String>
  public init(groups: Set<String>) { self.groups = groups }
  public func allows(_ row: Item) -> Bool {
    groups.contains(row.group) && !row.confidential && !row.hidden && row.remote == nil
      && row.identity == nil && row.status != "CANCELLED" && row.status != "DECLINED"
  }
  public func matches(
    _ agenda: Agenda, title: String = "", day: Date? = nil, calendar: Calendar = .current
  ) -> [Item] {
    let query = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let source = agenda.items.filter {
      allows($0) && (query.isEmpty || $0.title.localizedStandardContains(query))
    }
    if let day, let span = calendar.dateInterval(of: .day, for: day) {
      return source.filter { $0.undated != true }.flatMap { $0.occurrences(span.start..<span.end) }
        .sorted { $0.start < $1.start }
    }
    return source.sorted { $0.start < $1.start }
  }
  public func pending(_ agenda: Agenda, id: UUID) throws -> Item {
    guard let row = agenda.items.first(where: { $0.id == id }), allows(row), row.task, !row.done
    else { throw Failure("Tarea no disponible") }
    return row
  }
  public func complete(_ agenda: inout Agenda, expected: Item, now: Date) throws {
    let row = try pending(agenda, id: expected.id)
    guard row == expected else { throw Failure("La tarea ha cambiado. Revisa la versión actual.") }
    agenda.complete(row, now: now)
  }
  public func create(_ agenda: inout Agenda, title: String, start: Date, group: String, task: Bool)
    throws -> Item
  {
    let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard groups.contains(group), agenda.localGroups.contains(group), !value.isEmpty,
      value.count <= 512
    else { throw Failure("Revisa el calendario autorizado y el título") }
    var row = Item(value, at: start)
    row.group = group
    row.task = task
    row = agenda.tagged(row)
    agenda.save(row)
    return row
  }
}
