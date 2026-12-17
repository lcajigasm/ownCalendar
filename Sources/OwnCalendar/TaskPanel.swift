// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct TaskPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var filter = TaskFilter.pending
  @LocalState var list = ""
  @LocalState var input = ""
  @LocalState var draft: Draft?
  @LocalState var manual = false
  @AppStorage("carryTasks") var carry = true
  var body: some View {
    let now = Date()
    let past = filter == .today && carry ? state.agenda.tasks(.overdue, now: now) : []
    let rows = (past + state.agenda.tasks(filter, now: now)).filter {
      list.isEmpty || $0.group == list
    }
    let ordered = manual ? rows.sorted { ($0.rank ?? 0) < ($1.rank ?? 0) } : rows
    VStack(alignment: .leading, spacing: 12) {
      Text("Tareas locales").font(.title)
      HStack {
        Picker("Lista", selection: $list) {
          Text("Todas").tag("")
          ForEach(
            Set(state.agenda.items.filter(\.task).map(\.group) + ["Entrada"]).sorted(), id: \.self
          ) { Text($0) }
        }
        TextField("Nueva tarea sin fecha", text: $input).onSubmit { add() }
        Button("Añadir") { add() }.disabled(input.isEmpty)
      }
      Picker("Mostrar", selection: $filter) {
        ForEach(TaskFilter.allCases, id: \.self) { Text($0.rawValue) }
      }.pickerStyle(.segmented)
      Toggle("Mostrar también las vencidas en Hoy", isOn: $carry)
      Toggle("Orden manual", isOn: $manual)
      Text(
        "Incluye repeticiones hasta un año. Arrastra una tarea a un día de otra ventana para programarla."
      ).foregroundStyle(.secondary)
      List {
        ForEach(ordered, id: \.key) { row in
          HStack {
            Button {
              state.edit { $0.complete(row, now: Date()) }
            } label: {
              Image(systemName: row.done ? "checkmark.circle.fill" : "circle")
            }.buttonStyle(.plain).accessibilityLabel(row.done ? "Reabrir" : "Completar")
            VStack(alignment: .leading) {
              Button(row.title) {
                draft = Draft(row: row, original: row, single: row.frequency != .once)
              }.buttonStyle(.plain).strikethrough(row.done)
              HStack {
                Text(row.group)
                if let section = row.section { Text(section) }
                if let parent = row.parent,
                  let title = state.agenda.items.first(where: { $0.id == parent })?.title
                {
                  Text("↳ " + title)
                }
              }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(row.done ? 100:row.progress ?? 0)%")
            if row.undated == true {
              Text("Sin fecha")
            } else {
              Text(row.start, format: .dateTime.day().month().year())
            }
            Button("Subtarea") {
              var child = Item()
              child.group = row.group
              child.parent = row.id
              child.task = true
              child.undated = true
              draft = Draft(row: child)
            }.disabled(row.parent != nil)
          }.draggable(row.key)
        }.onMove { indices, destination in
          var reordered = ordered
          reordered.move(fromOffsets: indices, toOffset: destination)
          state.edit { agenda in
            for (rank, row) in reordered.enumerated() {
              if let i = agenda.items.firstIndex(where: { $0.id == row.id }) {
                agenda.items[i].rank = rank
              }
            }
          }
          manual = true
        }
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 740, height: 510).sheet(item: $draft) { Editor(draft: $0) }
  }
  func add() {
    guard !input.isEmpty else { return }
    var item = Item(input)
    item.group = list.isEmpty ? state.agenda.taskGroup ?? "Entrada" : list
    item.task = true
    item.undated = true
    state.edit { $0.save(item) }
    input = ""
    filter = .inbox
  }
}
