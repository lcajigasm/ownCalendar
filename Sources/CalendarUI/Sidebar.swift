// SPDX-License-Identifier: MPL-2.0
import Domain
import Foundation

public struct SidebarCalendar: Identifiable, Equatable {
  public let id: String, accountID: String, account: String, title: String
  public let local: Bool
  public var tasks: Bool
  public static func key(_ row: Item) -> String {
    guard let source = row.identity else { return row.group }
    return key(provider: source.provider, account: source.account, collection: source.collection)
  }
  private static func key(provider: String, account: String, collection: String) -> String {
    "external/" + [provider, account, collection].map { String($0.utf8.count) + ":" + $0 }.joined()
  }
  public static func build(agenda: Agenda, external: [Item], feeds: [UUID: String])
    -> [SidebarCalendar]
  {
    let names = Set(agenda.localGroups + (agenda.mirrors ?? []).map(\.destination))
    let taskGroups = Set(agenda.items.filter(\.task).map(\.group))
    var entries = names.map { group in
      SidebarCalendar(
        id: group, accountID: "local", account: "En este Mac", title: group, local: true,
        tasks: taskGroups.contains(group) || group == (agenda.taskGroup ?? "Entrada"))
    }
    var seen = Set<String>()
    for item in external {
      guard let identity = item.identity, seen.insert(key(item)).inserted else { continue }
      let names = item.group.components(separatedBy: " · ")
      let title = names.count > 1 ? names.dropFirst().joined(separator: " · ") : item.group
      entries.append(
        SidebarCalendar(
          id: key(item), accountID: "account/" + identity.account,
          account: names.count > 1 ? names[0] : "Calendario del sistema", title: title,
          local: false, tasks: item.task))
    }
    for (id, name) in feeds {
      entries.append(
        SidebarCalendar(
          id: key(provider: "ICS", account: id.uuidString, collection: name), accountID: "feeds",
          account: "Suscripciones", title: name, local: false, tasks: false))
    }
    return entries.sorted { a, b in
      if a.local != b.local { return a.local }
      if a.account != b.account {
        return a.account.localizedStandardCompare(b.account) == .orderedAscending
      }
      if a.title != b.title {
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
      }
      return a.id < b.id
    }
  }
}
