// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct CollectionPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var name = ""
  @LocalState var color = "Azul"
  @LocalState var original = ""
  @LocalState var deleting: String?
  @LocalState var problem = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Calendarios y listas").font(.title)
      Picker(
        "Citas predeterminadas",
        selection: Binding(
          get: { state.agenda.eventGroup ?? "Personal" },
          set: { name in state.edit { $0.eventGroup = name } })
      ) {
        ForEach(state.agenda.localGroups, id: \.self) { Text($0) }
      }
      Picker(
        "Tareas predeterminadas",
        selection: Binding(
          get: { state.agenda.taskGroup ?? "Entrada" },
          set: { name in state.edit { $0.taskGroup = name } })
      ) {
        ForEach(state.agenda.localGroups, id: \.self) { Text($0) }
      }
      HStack {
        TextField("Nombre local", text: $name)
        Picker("Color", selection: $color) {
          ForEach(["Azul", "Rojo", "Verde", "Morado"], id: \.self) { Text($0) }
        }.frame(width: 150)
        Button(original.isEmpty ? "Crear" : "Guardar") {
          do {
            var next = state.agenda
            guard
              original == name || !state.replicas.values.contains(where: { $0.group == original })
            else { throw Failure("Desvincula la cuenta antes de cambiar el nombre") }
            try next.rename(original, to: name, color: color)
            if state.update(next) {
              name = ""
              original = ""
              problem = ""
            }
          } catch { problem = error.localizedDescription }
        }.disabled(name.isEmpty)
      }
      if !problem.isEmpty { Text(problem).foregroundStyle(.red) }
      List {
        ForEach(state.agenda.collections) { info in
          HStack {
            Text(info.name)
            Spacer()
            Button("Editar") {
              original = info.name
              name = original
              color = state.agenda.colors?[name] ?? "Azul"
            }
            Button("Eliminar…") { deleting = info.name }.disabled(
              ["Personal", "Entrada"].contains(info.name)
                || state.replicas.values.contains(where: { $0.group == info.name }))
          }
        }
        ForEach(state.sources.flatMap(\.collections)) { info in
          VStack(alignment: .leading) {
            Text(info.name + " · " + info.origin)
            Text(
              (info.origin == "Calendario" ? "Permisos según la cita · " : "Solo lectura · ")
                + (info.updated?.formatted() ?? "Sin actualizar")
            )
            .foregroundStyle(.secondary)
          }
        }
      }
      Text(
        "Ocultar solo afecta a la vista. Desconectar el Mac o quitar una suscripción conserva los datos del servidor. No hay eliminación remota."
      )
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 530, height: 500).confirmationDialog(
      "Eliminar citas, tareas, plantillas y bloqueos locales de esta colección",
      isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
      presenting: deleting
    ) { name in
      Button("Eliminar " + name, role: .destructive) { state.edit { $0.deleteGroup(name) } }
    }
  }
}
