// SPDX-License-Identifier: MPL-2.0
import Automation
import CoreSpotlight
import Domain
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class SystemSearch {
  private let domain = "dev.owncalendar.mac.local"
  private var operation: Task<Void, Never>?
  func refresh(_ rows: [Item], issue: @escaping (String) -> Void) {
    guard !smoke else { return }
    let previous = operation
    previous?.cancel()
    operation = Task {
      await previous?.value
      guard !Task.isCancelled else { return }
      do {
        let index = CSSearchableIndex.default()
        try await index.deleteSearchableItems(withDomainIdentifiers: [domain])
        for first in stride(from: 0, to: rows.count, by: 250) {
          guard !Task.isCancelled else { return }
          let batch = rows[first..<min(first + 250, rows.count)].map { row in
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = row.title
            if row.undated != true {
              attributes.startDate = row.start
              attributes.endDate = row.end
            }
            return CSSearchableItem(
              uniqueIdentifier: row.id.uuidString, domainIdentifier: domain,
              attributeSet: attributes)
          }
          try await index.indexSearchableItems(batch)
        }
        if !Task.isCancelled { issue("") }
      } catch {
        if !Task.isCancelled { issue("No se pudo actualizar Spotlight. Vuelve a intentarlo.") }
      }
    }
  }
}

struct SearchPermissions: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Siri, Atajos y Spotlight").font(.title2)
      Text(
        "Selecciona los calendarios locales que estos servicios pueden consultar y modificar con confirmación. Spotlight recibe títulos y fechas. Se omiten los elementos privados, ocultos y externos."
      )
      List(state.agenda.localGroups, id: \.self) { name in
        Toggle(
          name,
          isOn: Binding(
            get: { state.allowedGroups.contains(name) },
            set: { enabled in
              if enabled {
                state.allowedGroups.insert(name)
              } else {
                state.allowedGroups.remove(name)
              }
            }))
      }
      Text(state.indexIssue).foregroundStyle(.red)
      HStack {
        Button("Revocar todos") { state.allowedGroups = [] }
        Button("Actualizar Spotlight") { state.refreshSearch() }
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
    }.padding().frame(width: 520, height: 410)
  }
}
