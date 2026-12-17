// SPDX-License-Identifier: MPL-2.0
import SwiftUI

/// Export only a fixed set of fields. Raw errors can contain paths, credentials and calendar names.
struct SupportReport {
  let system: String
  let storage: String
  let counts: String

  @MainActor init(_ state: AgendaState) {
    #if arch(arm64)
      let architecture = "arm64"
    #elseif arch(x86_64)
      let architecture = "x86_64"
    #else
      let architecture = "other"
    #endif
    let os = ProcessInfo.processInfo.operatingSystemVersion
    let version =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "dev"
    system = """
      ownCalendar \(version) (\(build))
      macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) · \(architecture)
      """
    storage = """
      SQLite disponible: \(state.store != nil)
      Recuperación activa: \(state.recovering)
      Incidencia en el índice: \(!state.indexIssue.isEmpty)
      """
    let accounts = state.replicas.values
    let pending = accounts.flatMap { $0.pending.values }
    counts = """
      Elementos locales: \(state.agenda.items.count)
      Borradores recuperados: \(state.recoveredDrafts.count)
      Copias locales: \(state.snapshots.count)
      Elementos externos: \(state.allExternal.count)
      Suscripciones: \(state.feeds.entries.count)
      Cuentas de sincronización: \(accounts.count)
      Cuentas con incidencias: \(accounts.filter { $0.issue != nil }.count)
      Cambios pendientes: \(pending.count)
      Conflictos: \(pending.filter { $0.conflict }.count)
      """
  }

  func text(includeCounts: Bool) -> String {
    [system, storage, includeCounts ? counts : nil].compactMap { $0 }.joined(separator: "\n\n")
      + "\n"
  }
}

struct SupportPanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  @LocalState private var includeCounts = false
  let report: SupportReport

  var body: some View {
    let preview = report.text(includeCounts: includeCounts)
    VStack(alignment: .leading, spacing: 14) {
      Text("Diagnóstico y soporte").font(.title2.bold())
      Text("Revisa el texto antes de guardarlo. No se envía ningún archivo automáticamente.")
      Toggle("Incluir recuentos de datos y sincronización", isOn: $includeCounts)
      ScrollView {
        Text(preview).font(.body.monospaced()).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding()
      }.frame(height: 300).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
      Text(
        "Las incidencias de GitHub son públicas. Usa datos de ejemplo para describir el problema."
      )
      .font(.callout)
      HStack {
        Link(
          "Abrir soporte",
          destination: URL(string: "https://github.com/lcajigasm/ownCalendar/issues")!)
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Guardar informe…") {
          if state.write(Data(preview.utf8), name: "ownCalendar-diagnostico.txt") { dismiss() }
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 560)
  }
}
