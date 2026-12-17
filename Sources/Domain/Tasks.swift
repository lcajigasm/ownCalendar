// SPDX-License-Identifier: MPL-2.0
import Foundation

public enum TaskFilter: String, CaseIterable {
  case inbox = "Sin fecha"
  case pending = "Pendientes"
  case today = "Hoy"
  case next = "Próximas"
  case overdue = "Vencidas"
  case completed = "Completadas"
}
extension Agenda {
  public func tasks(_ filter: TaskFilter, now: Date, calendar: Calendar = .current) -> [Item] {
    let today = calendar.startOfDay(for: now)
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
    let horizon = calendar.date(byAdding: .year, value: 1, to: tomorrow)!
    return items.filter { $0.task && !$0.hidden && ($0.undated == true || $0.start < horizon) }
      .flatMap { item in
        item.undated == true ? [item] : item.occurrences(item.start..<horizon)
      }.filter { row in
        if row.undated == true {
          return row.done ? filter == .completed : filter == .inbox || filter == .pending
        }
        switch filter {
        case .inbox: return false
        case .pending: return !row.done
        case .today: return !row.done && row.start >= today && row.start < tomorrow
        case .next: return !row.done && row.start >= tomorrow
        case .overdue: return !row.done && row.start < today
        case .completed: return row.done
        }
      }.sorted { $0.start < $1.start }
  }
  public mutating func complete(_ row: Item, now: Date) {
    var edited = row
    edited.done.toggle()
    if row.frequency != .once && row.afterCompletion == true && edited.done {
      var next = row
      next.start = now
      next.end = now.addingTimeInterval(row.end.timeIntervalSince(row.start))
      next.excluded = []
      next.extraDates = nil
      let remaining = row.count
      if remaining != 1 {
        next.count = 2
        next.afterCompletion = false
        if let future = next.occurrences(now..<Date.distantFuture).dropFirst().first {
          next = future
          next.id = UUID()
          next.uid = UUID().uuidString
          next.afterCompletion = true
          next.count = max(0, remaining - 1)
          edited.successor = next.id
          save(next)
        }
      }
    } else if !edited.done, let id = edited.successor {
      guard !items.contains(where: { $0.id == id && $0.done }) else { return }
      items.removeAll { $0.id == id }
      edited.successor = nil
    }
    replace(row, with: edited, single: row.afterCompletion != true)
  }
}
