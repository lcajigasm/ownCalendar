// SPDX-License-Identifier: MPL-2.0
import CalendarUI
import Domain
import SwiftUI

enum CalendarInk {
  static func tint(_ name: String?, task: Bool) -> Color {
    switch name {
    case "Rojo": return .red
    case "Verde": return .green
    case "Morado": return .purple
    case "Azul": return .blue
    default: return task ? .orange : .accentColor
    }
  }

  static func event(_ row: Item, in agenda: Agenda) -> Color {
    let name = row.local.color.isEmpty ? agenda.colors?[SidebarCalendar.key(row)] : row.local.color
    return tint(name, task: row.task)
  }
}

struct CalendarSidebar: View {
  @LocalState private var expanded: Set<String> = ["local"]
  let calendars: [SidebarCalendar]
  let colors: [String: String]
  @Binding var muted: Set<String>
  var accounts: [String] {
    var seen = Set<String>()
    return calendars.compactMap { seen.insert($0.accountID).inserted ? $0.accountID : nil }
  }
  var body: some View {
    ForEach(accounts, id: \.self) { account in
      let members = calendars.filter { $0.accountID == account }
      let names = Set(members.map(\.id))
      DisclosureGroup(
        isExpanded: Binding(
          get: { expanded.contains(account) },
          set: { if $0 { expanded.insert(account) } else { expanded.remove(account) } }
        )
      ) {
        ForEach(members) { entry in
          Toggle(
            isOn: Binding(
              get: { !muted.contains(entry.id) },
              set: { enabled in
                if enabled { muted.remove(entry.id) } else { muted.insert(entry.id) }
              })
          ) {
            Text(entry.title)
          }.toggleStyle(
            CalendarVisibility(
              tint: CalendarInk.tint(colors[entry.id], task: entry.tasks), tasks: entry.tasks)
          )
          .contextMenu {
            Button("Mostrar solo este") { muted = Set(calendars.map(\.id)).subtracting([entry.id]) }
            Button("Mostrar solo esta cuenta") {
              muted = Set(calendars.map(\.id)).subtracting(names)
            }
            Button("Mostrar todos") { muted = [] }
          }
        }
      } label: {
        HStack {
          Text(members.first?.account ?? "")
          Spacer()
          Button {
            if names.isSubset(of: muted) { muted.subtract(names) } else { muted.formUnion(names) }
          } label: {
            Image(systemName: names.isSubset(of: muted) ? "eye.slash" : "eye")
          }
          .buttonStyle(.borderless).accessibilityLabel(
            names.isSubset(of: muted) ? "Mostrar cuenta" : "Ocultar cuenta")
        }
      }
    }
  }
}

private struct CalendarVisibility: ToggleStyle {
  let tint: Color
  let tasks: Bool
  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack(spacing: 8) {
        Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
          .foregroundStyle(tint).font(.body.weight(.medium))
        configuration.label.foregroundStyle(configuration.isOn ? .primary : .secondary)
        Spacer()
        if tasks { Image(systemName: "checklist").foregroundStyle(.secondary) }
      }.contentShape(Rectangle())
    }.buttonStyle(.plain)
      .accessibilityRepresentation {
        Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox)
      }
  }
}
