// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct Migration: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  let preview: ImportPreview
  @LocalState var destination = "Importados"
  var body: some View {
    let simulation = preview.simulate(in: state.agenda, destination: destination)
    let additions = simulation.0.items.count - state.agenda.items.count
    VStack(alignment: .leading, spacing: 14) {
      Text("Revisar importación").font(.title)
      Text(
        "Antes de importar desde Calendario, BusyCal o Fantastical, conecta las cuentas del Mac y exporta solo tus calendarios locales. Los eventos externos visibles no se deduplican con el archivo."
      )
      TextField("Calendario de nuevos elementos", text: $destination)
      Text(
        "\(additions) nuevos · \(preview.accepted.count-additions) coincidencias · \(preview.rejected.count) omitidos"
      )
      if !preview.unsupported.isEmpty {
        Text(
          "Propiedades conservadas sin editor: "
            + preview.unsupported.sorted().joined(separator: ", ")
        ).foregroundStyle(.orange)
      }
      List(simulation.1.indices, id: \.self) { i in Text(simulation.1[i]) }
      Text(
        "Se mantienen las anotaciones locales de las coincidencias. ⌘Z revierte la importación completa."
      )
      HStack {
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Guardar informe…") {
          state.write(Data(simulation.1.joined(separator: "\n").utf8), name: "importacion.txt")
        }
        Spacer()
        Button("Importar") { if state.update(simulation.0) { dismiss() } }.disabled(
          destination.isEmpty)
      }
    }.padding(24).frame(width: 580, height: 500)
  }
}
