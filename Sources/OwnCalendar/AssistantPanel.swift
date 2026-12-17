// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct ImportDraft: Decodable {
  let title: String, group: String, grant: String
  let action: String?, target: String?
}
private struct ReviewRequest {
  let file: URL
  let row: Item
  let action: String
}
struct AssistantPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var groups = Set<String>()
  @LocalState var allow = false
  @LocalState private var requests = false
  @LocalState private var proposal: ReviewRequest?
  @LocalState var folder: URL?
  @LocalState var log = ""
  @LocalState var issues = ""
  @LocalState var pending: [URL] = []
  @LocalState var draft: Draft?
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Asistentes locales").font(.title)
      Text(
        "Cada carpeta es un permiso independiente. El asistente podrá leer una instantánea de 7 días durante una hora. Los datos se guardan en la carpeta elegida. No la compartas con terceros."
      )
      ScrollView {
        VStack(alignment: .leading) {
          ForEach(state.agenda.localGroups, id: \.self) { name in
            Toggle(
              name,
              isOn: Binding(
                get: { groups.contains(name) },
                set: { if $0 { groups.insert(name) } else { groups.remove(name) } }))
          }
        }
      }
      Toggle("Permitir proponer borradores para revisión", isOn: $allow)
      Toggle("Permitir solicitar invitaciones y borrados con confirmación", isOn: $requests)
        .disabled(!allow)
      Button("Seleccionar carpeta…") {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folder = url
        refresh()
      }
      if let folder {
        Text(folder.path).textSelection(.enabled)
        HStack {
          Button("Crear permiso") { grant(folder) }.disabled(groups.isEmpty)
          Button("Actualizar") { refresh() }
          Button("Revocar", role: .destructive) { revoke(folder) }
        }
        Text(issues)
        List(pending, id: \.self) { url in
          Button("Revisar " + url.lastPathComponent) { review(url) }
        }
        TextEditor(text: .constant(log)).font(.caption.monospaced()).frame(height: 100)
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 580, height: 650).sheet(item: $draft) { Editor(draft: $0) }
      .confirmationDialog(
        "Solicitud del asistente",
        isPresented: Binding(get: { proposal != nil }, set: { if !$0 { proposal = nil } }),
        titleVisibility: .visible, presenting: proposal
      ) { request in
        if request.action == "request_delete" {
          Button("Eliminar de la agenda", role: .destructive) { confirm(request) }
        } else {
          Button("Abrir editor para revisar la invitación") { confirm(request) }
        }
        Button("Cancelar", role: .cancel) {}
      } message: { request in
        Text(request.row.title + " · " + request.row.group + " · " + request.row.start.formatted())
      }
  }
  private func reviewable(_ row: Item) -> Bool {
    !row.hidden && !row.confidential && row.remote == nil && row.identity == nil
      && row.frequency == .once && row.original == nil && (row.extraDates ?? []).isEmpty

  }
  func grant(_ folder: URL) {
    let start = Date()
    let end = start.addingTimeInterval(7 * 86400)
    let rows = state.agenda.rows(start..<end).filter {
      groups.contains($0.group) && !$0.hidden && $0.remote == nil
    }
    let parents = Set(state.agenda.items.compactMap { $0.parent })
    let entries: [[String: Any]] = rows.map {
      [
        "reviewable": requests && allow && reviewable($0) && !parents.contains($0.id), "id": $0.key,
        "title": $0.confidential ? "Ocupado" : $0.title, "group": $0.group,
        "start": $0.start.timeIntervalSince1970, "end": $0.end.timeIntervalSince1970,
      ]
    }
    let slots = openings(in: start..<end, busy: rows, minutes: 30, padding: 0).map {
      [$0.start.timeIntervalSince1970, $0.end.timeIntervalSince1970]
    }
    let payload: [String: Any] = [
      "id": UUID().uuidString, "groups": groups.sorted(), "drafts": allow,
      "requests": requests && allow,
      "expires": start.timeIntervalSince1970 + 3600, "items": entries, "slots": slots,
      "owner": "ownCalendar",
    ]
    do {
      try JSONSerialization.data(withJSONObject: payload).write(
        to: folder.appending(path: "access.json"), options: .withoutOverwriting)
      issues = "Permiso creado"
      refresh()
    } catch { issues = error.localizedDescription }
  }
  func read(_ folder: URL) throws -> [String: Any] {
    guard
      let value = try JSONSerialization.jsonObject(
        with: Data(contentsOf: folder.appending(path: "access.json"))) as? [String: Any],
      value["owner"] as? String == "ownCalendar"
    else { throw Failure("Permiso desconocido") }
    return value
  }
  func revoke(_ folder: URL) {
    do {
      _ = try read(folder)
      try FileManager.default.removeItem(at: folder.appending(path: "access.json"))
      issues = "Permiso revocado"
      refresh()
    } catch { issues = error.localizedDescription }
  }
  func refresh() {
    guard let folder else { return }
    log = (try? String(contentsOf: folder.appending(path: "access.log"), encoding: .utf8)) ?? ""
    pending =
      (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "draft" }) ?? []
  }
  private func validate(_ url: URL) throws -> (ImportDraft, Item?) {
    let settings = try read(url.deletingLastPathComponent())
    let entry = try JSONDecoder().decode(ImportDraft.self, from: Data(contentsOf: url))
    guard settings["id"] as? String == entry.grant, settings["drafts"] as? Bool == true,
      (settings["groups"] as? [String])?.contains(entry.group) == true,
      state.agenda.localGroups.contains(entry.group),
      (settings["expires"] as? Double ?? 0) > Date().timeIntervalSince1970
    else { throw Failure("Permiso no válido") }
    guard let action = entry.action else { return (entry, nil) }
    guard ["request_send", "request_delete"].contains(action),
      settings["requests"] as? Bool == true,
      let key = entry.target, let items = settings["items"] as? [[String: Any]],
      let saved = items.first(where: { $0["id"] as? String == key }),
      saved["reviewable"] as? Bool == true, saved["group"] as? String == entry.group,
      let row = state.agenda.items.first(where: { $0.key == key && $0.group == entry.group }),
      reviewable(row), !state.agenda.items.contains(where: { $0.parent == row.id }),
      saved["title"] as? String == row.title,
      saved["end"] as? Double == row.end.timeIntervalSince1970
    else { throw Failure("La solicitud ya no corresponde a una cita disponible") }
    return (entry, row)
  }
  private func confirm(_ request: ReviewRequest) {
    do {
      let (entry, current) = try validate(request.file)
      guard let current, current == request.row, entry.action == request.action else {
        throw Failure("La solicitud ha cambiado")
      }
      if request.action == "request_delete" {
        var next = state.agenda
        next.items.removeAll { $0.id == current.id }
        guard state.update(next) else { return }
      } else {
        draft = Draft(row: current, original: current)
      }
      try FileManager.default.removeItem(at: request.file)
      refresh()
    } catch { issues = error.localizedDescription }
  }
  func review(_ url: URL) {
    do {
      let (entry, current) = try validate(url)
      if let current, let action = entry.action {
        proposal = ReviewRequest(file: url, row: current, action: action)
        return
      }
      var row = Item(entry.title)
      row.group = entry.group
      draft = Draft(row: row)
    } catch { issues = error.localizedDescription }
  }
}
