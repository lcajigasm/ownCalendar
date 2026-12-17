// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct BatchEditor: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  let ids: Set<UUID>
  @LocalState var selected = Set<UUID>()
  @LocalState var clipboard: [Item] = []
  @LocalState var cut = false
  @LocalState var target = Date()
  @LocalState var deleting = false
  var body: some View {
    let local = state.agenda.items.filter {
      ids.contains($0.id) && $0.frequency == .once && $0.original == nil
    }
    VStack(alignment: .leading, spacing: 12) {
      Text("Edición múltiple local").font(.title)
      Text(
        "Selecciona con ⌘ o ⇧. Solo citas y tareas independientes. Cortar conserva los originales hasta pegar. Escape cierra el panel."
      )
      List(local, selection: $selected) { item in
        HStack {
          Text(item.start.formatted())
          TextField(
            "Título",
            text: Binding(
              get: { item.title },
              set: { title in
                guard !title.isEmpty else { return }
                state.edit { agenda in
                  if let i = agenda.items.firstIndex(where: { $0.id == item.id }) {
                    agenda.items[i].title = title
                  }
                }
              }))
        }.tag(item.id)
          .contextMenu {
            Button("Duplicar") {
              clipboard = [item]
              cut = false
              paste()
            }
            Button("Seleccionar") { selected.insert(item.id) }
          }
      }
      HStack {
        Button("Cortar") {
          clipboard = local.filter { selected.contains($0.id) }
          cut = true
        }.keyboardShortcut("x")
        Button("Copiar") {
          clipboard = local.filter { selected.contains($0.id) }
          cut = false
        }.keyboardShortcut("c")
        Button("Eliminar…", role: .destructive) { deleting = true }.disabled(selected.isEmpty)
        DatePicker("Destino", selection: $target)
        Button("Pegar") { paste() }.keyboardShortcut("v").disabled(clipboard.isEmpty)
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(20).frame(width: 700, height: 440).confirmationDialog(
      "Eliminar selección local", isPresented: $deleting
    ) {
      Button("Eliminar", role: .destructive) {
        state.edit { $0.items.removeAll { selected.contains($0.id) } }
        selected = []
      }
    }
  }
  func paste() {
    guard let earliest = clipboard.map(\.start).min() else { return }
    var next = state.agenda
    for source in clipboard {
      var row = source.moved(
        to: target.addingTimeInterval(source.start.timeIntervalSince(earliest)))
      if !cut {
        row.id = UUID()
        row.uid = UUID().uuidString
        row.identity = nil
        row.successor = nil
      } else if !next.items.contains(source) {
        state.error = "La selección cambió. Vuelve a cortar."
        return
      }
      next.save(row)
    }
    if state.update(next) && cut {
      clipboard = []
      cut = false
    }
  }
}
