import CalendarUI
import Domain
import SwiftUI

struct CalendarSidebar: View {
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
      DisclosureGroup {
        ForEach(members) { entry in
          Toggle(
            isOn: Binding(
              get: { !muted.contains(entry.id) },
              set: { enabled in
                if enabled { muted.remove(entry.id) } else { muted.insert(entry.id) }
              })
          ) {
            HStack {
              Image(systemName: entry.tasks ? "checklist" : "calendar").foregroundStyle(tint(entry))
              Text(entry.title)
            }.accessibilityElement(children: .combine)
          }.contextMenu {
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
  func tint(_ entry: SidebarCalendar) -> Color {
    let palette: [String: Color] = [
      "Rojo": .red, "Verde": .green, "Morado": .purple, "Azul": .blue,
    ]
    return palette[colors[entry.id] ?? ""] ?? (entry.tasks ? .orange : .accentColor)
  }
}
