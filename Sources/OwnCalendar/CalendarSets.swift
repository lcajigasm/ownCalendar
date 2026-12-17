// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct SaveCalendarSet: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  let groups: Set<String>
  let labels: [String]
  let view: String
  let filter: String
  let tasksOnly: Bool
  @LocalState private var name = ""
  @LocalState private var event = ""
  @LocalState private var task = ""
  @LocalState private var shortcut = 0
  @LocalState private var issue = ""
  var body: some View {
    Form {
      Text("Guardar conjunto").font(.title2)
      TextField("Nombre", text: $name)
      Text(
        [view, filter, labels.sorted().joined(separator: ", ")].filter { !$0.isEmpty }.joined(
          separator: " · "))
      if filter.hasPrefix("fts:") {
        Text("Los conjuntos con búsqueda de texto completo solo están disponibles en la ventana.")
      }
      destination("Nuevas citas", selection: $event)
      destination("Nuevas tareas", selection: $task)
      Picker("Atajo", selection: $shortcut) {
        Text("Ninguno").tag(0)
        ForEach(1...9, id: \.self) { n in Text("⌥⌘" + String(n)).tag(n) }
      }
      if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
      HStack {
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Guardar") {
          var agenda = state.agenda
          do {
            try agenda.saveSet(
              CalendarSet(
                name: name, groups: groups, view: view, filter: filter, tasksOnly: tasksOnly,
                eventGroup: event.isEmpty ? nil : event, taskGroup: task.isEmpty ? nil : task,
                shortcut: shortcut == 0 ? nil : shortcut))
            if state.update(agenda) { dismiss() }
          } catch { issue = error.localizedDescription }
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(20).frame(width: 450)
  }
  func destination(_ label: String, selection: Binding<String>) -> some View {
    Picker(label, selection: selection) {
      Text("Predeterminado general").tag("")
      ForEach(state.agenda.localGroups.filter(groups.contains), id: \.self) { Text($0).tag($0) }
    }
  }
}
