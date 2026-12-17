// SPDX-License-Identifier: MPL-2.0
import Domain
import Storage
import SwiftUI

struct ProfilePanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  @LocalState private var key = ""
  @LocalState private var show = false
  @LocalState private var file: URL?
  @LocalState private var remote: PrivateProfile?
  @LocalState private var local: Agenda?
  @LocalState private var notice = ""
  @LocalState private var confirm = false
  @LocalState private var uploading = false
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Perfil privado entre Macs").font(.title2.bold())
      Text(
        "Sincronización manual por carpeta. Incluye ajustes de vista, colores, plantillas, filtros, conjuntos y detalles privados de citas locales. El archivo está cifrado. Guarda la clave por separado para usarla en el otro Mac."
      )
      HStack {
        if show {
          TextField("Clave de perfil", text: $key)
        } else {
          SecureField("Clave de perfil", text: $key)
        }
        Toggle("Mostrar", isOn: $show)
        Button("Generar clave") {
          key = PrivateProfile.newKey()
          show = true
        }.disabled(!key.isEmpty)
      }
      Button("Elegir carpeta y comparar…") {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        guard picker.runModal() == .OK, let url = picker.url else { return }
        let target = url.appending(path: "ownCalendar.ocprofile")
        file = nil
        do {
          remote = try PrivateProfile.read(target, secret: key)
          file = target
          local = state.agenda
          notice = ""
        } catch { notice = error.localizedDescription }
      }.disabled(key.isEmpty)
      if let file, let local {
        Text(file.path).font(.caption)
        Text("Mac · " + PrivateProfile(local).summary)
        Text("Carpeta · " + (remote?.summary ?? "Sin perfil"))
        HStack {
          Button("Publicar desde este Mac") {
            uploading = true
            confirm = true
          }
          Button("Aplicar a este Mac") {
            uploading = false
            confirm = true
          }
          .disabled(remote == nil || state.recovering)
        }
      }
      if !notice.isEmpty { Text(notice).textSelection(.enabled) }
      HStack {
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
    }.padding(24).frame(width: 570)
      .onChange(of: key) { _, _ in
        file = nil
        remote = nil
        local = nil
        notice = ""
      }
      .alert(
        uploading ? "¿Reemplazar el perfil de la carpeta?" : "¿Reemplazar el perfil del Mac?",
        isPresented: $confirm
      ) {
        Button("Cancelar", role: .cancel) {}
        Button("Reemplazar", role: .destructive) { transfer() }
      } message: {
        Text(
          "Se sustituye el perfil de destino, incluidas las plantillas y los filtros. Las anotaciones solo cambian en las citas coincidentes. No se combinan cambios simultáneos."
        )
      }
  }

  private func transfer() {
    guard let local, let file else { return }
    defer {
      self.file = nil
      self.local = nil
      remote = nil
    }
    do {
      guard state.agenda == local else { throw Failure("La agenda cambió. Vuelve a comparar.") }
      if uploading {
        try PrivateProfile(local).publish(file, secret: key, expected: remote?.revision)
        notice = "Perfil publicado. Conserva la clave fuera de la carpeta."
      } else {
        guard let remote, try PrivateProfile.read(file, secret: key) == remote else {
          throw Failure("El perfil cambió. Vuelve a comparar.")
        }
        guard state.update(try remote.applying(to: local)) else {
          throw Failure("No se pudo guardar el perfil en la agenda.")
        }
        notice = "Perfil aplicado. Puedes deshacer el cambio con ⌘Z."
      }
    } catch { notice = error.localizedDescription }
  }
}
