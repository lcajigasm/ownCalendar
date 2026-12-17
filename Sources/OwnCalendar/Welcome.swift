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
      Text("iCloud, Google y Microsoft Exchange").font(.headline)
      Text(
        "Si ya ves tus citas en Calendario de Apple, pulsa Mostrar datos del Mac. Si falta una cuenta, abre Calendario → Añadir cuenta y activa Calendarios. Vuelve aquí cuando aparezcan tus citas."
      )
      Link(
        "Cómo añadir una cuenta",
        destination: URL(string: "https://support.apple.com/es-es/guide/calendar/icl4308d6701/mac")!
      )
      Text(
        "Para mostrar tus citas y tareas con fecha, macOS pedirá acceso a Calendario y Recordatorios. La conexión se recuerda hasta que la desconectes. Puedes crear, editar y borrar citas en calendarios editables. Las tareas son de solo lectura. Puedes denegar uno de los dos permisos."
      )
      Button("Mostrar datos del Mac") {
        waiting = true
        Task {
          await state.connect()
          presented = false
        }
      }.disabled(waiting)
    }.padding(30).frame(width: 510).interactiveDismissDisabled(waiting)
  }
}
