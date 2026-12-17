// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI
import Sync

struct SyncPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var group = "Personal"
  @LocalState var file: URL?
  @LocalState var revision: SharedRevision?
  @LocalState var comparison: Reconciliation?
  @LocalState var initial: [Item] = []
  @LocalState var issue = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Intercambio por carpeta").font(.title)
      Text(
        "Elige una carpeta propia o compartida de confianza. Se guardará una colección sin adjuntos, anotaciones privadas ni claves. Los títulos, notas y asistentes sí se comparten, incluso los de citas privadas."
      )
      Picker("Calendario local", selection: $group) {
        ForEach(state.agenda.localGroups, id: \.self) { Text($0) }
      }.disabled(file != nil)
      Button("Elegir carpeta y comparar…") {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        file = url.appending(path: "agenda-compartida.json")
        compare()
      }
      if let file {
        Text(file.path).font(.caption)
        Button("Actualizar comparación") { compare() }
      }
      if let comparison {
        Text(
          "\(comparison.items.count) elementos conciliados · \(comparison.conflicts.count) conflictos"
        )
        List(comparison.conflicts) { diff in
          VStack(alignment: .leading) {
            Text(diff.fields.joined(separator: ", ")).bold()
            Text("Mac · " + describe(diff.local))
            Text("Carpeta · " + describe(diff.incoming))
            HStack {
              Button("Usar Mac") { resolve(diff, true, false) }
              Button("Usar carpeta") { resolve(diff, false, false) }
              Button("Conservar copia") { resolve(diff, true, true) }
            }
          }
        }
        Button("Publicar y aplicar a este Mac") { publish() }.disabled(
          !comparison.conflicts.isEmpty)
      }
      if !issue.isEmpty { Text(issue).foregroundStyle(.secondary) }
      Spacer()
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 580, height: 540)
  }
  func describe(_ item: Item?) -> String {
    guard let row = item else { return "Eliminado" }
    return [row.title, row.start.formatted(), row.end.formatted(), row.place, row.notes, row.tags]
      .joined(separator: " · ")
  }
  func resolve(_ diff: Difference, _ local: Bool, _ copy: Bool) {
    comparison?.resolve(diff, keepLocal: local, copy: copy)
  }
  func compare() {
    guard let file else { return }
    comparison = nil
    do {
      revision = try SharedRevision.read(from: file)
      initial = state.agenda.items.filter { $0.group == group }
      let base = state.agenda.checkpoints?[file.path + "|" + group]
      guard revision != nil || base == nil else {
        throw Failure("Falta el archivo compartido. Se conservan los datos locales.")
      }
      let remote = (revision?.items ?? []).map { row in
        var edited = row
        edited.group = group
        return edited
      }
      comparison = try Reconciliation(
        base: base?.items ?? [], local: SharedRevision(items: initial).items, incoming: remote)
      issue = ""
    } catch { issue = error.localizedDescription }
  }
  func publish() {
    guard let file, let comparison, comparison.conflicts.isEmpty else { return }
    guard initial == state.agenda.items.filter({ $0.group == group }) else {
      issue = "La agenda ha cambiado. Actualiza la comparación."
      return
    }
    do {
      var next = state.agenda
      next.items.removeAll { $0.group == group }
      for var row in comparison.items {
        guard !next.items.contains(where: { $0.id == row.id }) else {
          throw Failure("Este elemento ya pertenece a otro calendario")
        }
        if let local = initial.first(where: { $0.id == row.id }) {
          row.details = local.details
          row.hidden = local.hidden
          row.attachments = local.attachments
          row.unmapped = local.unmapped
        }
        next.save(row)
      }
      let shared = SharedRevision(items: comparison.items)
      try shared.publish(to: file, expected: revision?.token)
      if next.checkpoints == nil { next.checkpoints = [:] }
      next.checkpoints?[file.path + "|" + group] = shared
      if state.update(next) {
        dismiss()
      } else {
        issue = "Carpeta actualizada. Vuelve a comparar para recuperar el cambio."
      }
    } catch { issue = error.localizedDescription }
  }
}
