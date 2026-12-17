// SPDX-License-Identifier: MPL-2.0
import CoreLocation
import Domain
import SwiftUI

@MainActor final class SetLocator: NSObject, ObservableObject, CLLocationManagerDelegate {
  @Published var location: CLLocation?
  @Published var issue = ""
  private let manager = CLLocationManager()
  private var enabled = false
  func enable(_ value: Bool) {
    enabled = value
    if manager.delegate == nil { manager.delegate = self }
    if !value {
      manager.stopUpdatingLocation()
      location = nil
      issue = ""
      return
    }
    switch manager.authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse:
      manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
      manager.distanceFilter = 100
      manager.startUpdatingLocation()
    case .notDetermined: manager.requestWhenInUseAuthorization()
    default:
      location = nil
      issue = "Permite la ubicación en Ajustes del Sistema."
    }
  }
  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    Task { @MainActor in if self.enabled { self.enable(true) } }
  }
  nonisolated func locationManager(
    _ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]
  ) {
    guard let latest = locations.last, latest.horizontalAccuracy >= 0,
      abs(latest.timestamp.timeIntervalSinceNow) < 300
    else { return }
    Task { @MainActor in
      if self.enabled {
        self.location = latest
        self.issue = ""
      }
    }
  }
  nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    Task { @MainActor in
      if self.enabled {
        self.location = nil
        self.issue = error.localizedDescription
      }
    }
  }
}

struct SetAutomation: View {
  @EnvironmentObject var state: AgendaState
  @ObservedObject var locator: SetLocator
  @Environment(\.dismiss) var dismiss
  @LocalState var radius = 500.0
  @LocalState var priority = 1
  @LocalState var query = ""
  @LocalState var tag = ""
  @LocalState var applyExisting = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Activación por ubicación").font(.headline)
      Text(
        "Activa la ubicación en la barra lateral y guarda el lugar actual. Se elige la prioridad más alta. Las coordenadas quedan en la agenda y en las copias."
      )
      Text(locator.issue)
      Stepper("Radio: " + String(Int(radius)) + " m", value: $radius, in: 200...10000, step: 100)
      Stepper("Prioridad: " + String(priority), value: $priority, in: 1...100)
      ForEach(state.agenda.calendarSets ?? []) { set in
        HStack {
          Text(set.name)
          if let region = set.location {
            Text("\(Int(region.radius)) m · prioridad \(region.priority)")
            Button("Quitar") { assign(set, nil) }
          }
          Spacer()
          Button("Usar lugar actual") {
            guard let point = locator.location else { return }
            assign(
              set,
              SetLocation(
                latitude: point.coordinate.latitude, longitude: point.coordinate.longitude,
                radius: radius, priority: priority))
          }.disabled(locator.location == nil)
        }
      }
      Divider()
      Text("Etiquetado automático al guardar en el editor").font(.headline)
      ForEach(state.agenda.tagRules ?? []) { rule in
        HStack {
          Text(rule.query + " → " + rule.tag)
          Spacer()
          Button("Eliminar") { state.edit { $0.tagRules?.removeAll { $0.id == rule.id } } }
        }
      }
      TextField("Filtro, por ejemplo lugar:Madrid", text: $query)
      TextField("Etiqueta", text: $tag)
      let rule = try? TagRule(query: query, tag: tag)
      let matches = state.agenda.items.filter { rule?.applies(to: $0) == true }
      Text("Simulación · \(matches.count) cambios")
      List(matches) { item in Text(item.confidential ? "Privado" : item.title) }
      Toggle("Aplicar también a los elementos de la simulación", isOn: $applyExisting)
      HStack {
        Button("Guardar regla") {
          guard let rule else { return }
          state.edit { agenda in
            agenda.tagRules = (agenda.tagRules ?? []) + [rule]
            if applyExisting {
              for var item in matches {
                item.tags += (item.tags.isEmpty ? "" : ",") + rule.tag
                agenda.save(item)
              }
            }
          }
          query = ""
          tag = ""
          applyExisting = false
        }.disabled(rule == nil)
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
    }.padding(24).frame(width: 600, height: 620)
  }
  func assign(_ set: CalendarSet, _ region: SetLocation?) {
    state.edit { agenda in
      guard let i = agenda.calendarSets?.firstIndex(where: { $0.id == set.id }) else { return }
      agenda.calendarSets?[i].location = region
    }
  }
}
