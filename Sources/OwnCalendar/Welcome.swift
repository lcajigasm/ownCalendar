// SPDX-License-Identifier: MPL-2.0
import SwiftUI

struct Welcome: View {
  @EnvironmentObject var state: AgendaState
  @Binding var presented: Bool
  @LocalState private var waiting = false
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Image(systemName: "calendar").font(.system(size: 44)).foregroundStyle(.tint)
      Text("Tu primera agenda").font(.largeTitle.bold())
      Text(
        "Los datos locales se guardan en este Mac. Puedes cambiar de opción más tarde desde la barra lateral o Archivo."
      )
      Button("Empezar sin conectar cuentas") { presented = false }.keyboardShortcut(.defaultAction)
      Button("Importar un archivo ICS…") {
        presented = false
        state.read(backup: false)
      }
      Divider()
      Text(
        "Para mostrar tus citas y tareas con fecha, macOS pedirá acceso a Calendario y Recordatorios. La app solo los consulta. Puedes denegar uno de los dos permisos."
      )
      Button("Mostrar datos del Mac") {
        waiting = true
        Task {
          await state.connect()
          presented = false
        }
      }.disabled(waiting)
    }.padding(30).frame(width: 450).interactiveDismissDisabled(waiting)
  }
}
