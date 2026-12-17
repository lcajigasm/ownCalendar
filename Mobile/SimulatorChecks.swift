// SPDX-License-Identifier: MPL-2.0
#if targetEnvironment(simulator)
  import Domain
  import EventKit
  import SwiftUI

  extension AgendaState {
    // The runner creates a new simulator for every invocation. Only local calendars
    // are eligible, and cleanup is limited to the calendar created by this run.
    func testEventKit() async throws {
      await connect()
      guard connected, let source = store.sources.first(where: { $0.sourceType == .local }) else {
        throw Failure("No se encontró una fuente local de EventKit con acceso completo.")
      }
      let calendar = EKCalendar(for: .event, eventStore: store)
      calendar.source = source
      calendar.title = "ownCalendar QA " + UUID().uuidString
      try store.saveCalendar(calendar, commit: true)
      defer { try? store.removeCalendar(calendar, commit: true) }
      refresh()
      guard let target = systemDestinations.first(where: { $0.id == calendar.calendarIdentifier })
      else { throw Failure("Falta el destino local de pruebas.") }
      let sample = Item("Control de sincronización", at: Date().addingTimeInterval(3600))
      let creation = SystemDraft(row: sample, original: nil, epoch: connectionEpoch)
      try writeSystem(creation, to: target, changes: sample)
      let second = AgendaState()
      func editor(_ owner: AgendaState, title: String, phase: String) async throws -> SystemDraft {
        // A second EKEventStore updates its cached objects on a later run loop turn.
        for _ in 0..<40 {
          owner.refresh()
          let matches =
            owner.systemEvents?.items.filter { $0.identity?.collection == target.id } ?? []
          if matches.count > 1 { throw Failure("Duplicado en " + phase) }
          if let row = matches.first, row.title == title {
            guard let entry = owner.systemDraft(for: row) else {
              throw Failure(
                "Cita de solo lectura en " + phase + ", destinos: "
                  + String(owner.systemDestinations.count))
            }
            return entry
          }
          try await Task.sleep(for: .milliseconds(100))
        }
        throw Failure(
          "No se recibió el cambio en " + phase + ", eventos: "
            + String(owner.systemEvents?.items.count ?? -1))
      }
      let original = try await editor(self, title: sample.title, phase: "creación")
      let external = try await editor(second, title: sample.title, phase: "reapertura")
      var revised = external.row
      revised.title = "Modificación externa"
      try second.writeSystem(external, to: target, changes: revised)
      guard (try? writeSystem(original, to: target, changes: nil)) == nil else {
        throw Failure("Se aceptó una eliminación obsoleta.")
      }
      let latest = try await editor(self, title: revised.title, phase: "edición externa")
      try writeSystem(latest, to: target, changes: nil)
      for _ in 0..<40 {
        second.refresh()
        if second.systemEvents?.items.contains(where: { $0.identity?.collection == target.id })
          == false
        {
          break
        }
        try await Task.sleep(for: .milliseconds(100))
      }
      guard
        second.systemEvents?.items.contains(where: { $0.identity?.collection == target.id })
          == false
      else { throw Failure("El borrado no llegó al segundo lector.") }
      var series = sample
      series.frequency = .weekly
      series.count = 3
      series.alert = 15
      series.title = "Serie de prueba"
      try writeSystem(
        SystemDraft(row: series, original: nil, epoch: connectionEpoch),
        to: target, changes: series)
      func occurrences(_ count: Int) async throws -> [Item] {
        for _ in 0..<40 {
          second.refresh()
          let matches =
            second.systemEvents?.items.filter { $0.identity?.collection == target.id } ?? []
          if matches.count == count { return matches }
          try await Task.sleep(for: .milliseconds(100))
        }
        throw Failure("No se recibieron las apariciones esperadas.")
      }
      let three = try await occurrences(3)
      guard Set(three.map(\.id)).count == 3, let middle = second.systemDraft(for: three[1])
      else { throw Failure("Apariciones sin identidad propia.") }
      try second.writeSystem(middle, to: target, changes: nil)
      let remaining = try await occurrences(2)
      guard remaining.map(\.start) == [three[0].start, three[2].start]
      else { throw Failure("Se borró una aparición diferente.") }
      let far = Calendar.current.date(byAdding: .year, value: 3, to: sample.start)!
      let distant = Item("Viaje futuro", at: far)
      try writeSystem(
        SystemDraft(row: distant, original: nil, epoch: connectionEpoch),
        to: target, changes: distant)
      let window = UUID()
      let duplicate = UUID()
      second.showSystemInterval(far..<distant.end, in: window)
      second.showSystemInterval(far.addingTimeInterval(-3600)..<distant.end, in: duplicate)
      let extended = try await occurrences(3)
      guard extended.last?.title == distant.title else {
        throw Failure("No se cargó la cita futura.")
      }
      second.showSystemInterval(nil, in: window)
      _ = try await occurrences(3)
      second.showSystemInterval(nil, in: duplicate)
      _ = try await occurrences(2)
      disconnect()
      guard !AgendaState().connected,
        (try? writeSystem(creation, to: target, changes: sample)) == nil
      else { throw Failure("No se respetó la desconexión.") }
    }

    func simulatorScenario() async {
      let args = CommandLine.arguments
      guard args.contains(where: { $0 == "--store-sample" || $0.hasPrefix("--eventkit-") }) else {
        return
      }
      let result = URL.documentsDirectory.appendingPathComponent("qa-result.txt")
      do {
        if args.contains("--eventkit-test") {
          try await testEventKit()
          await connect()
          guard connected else { throw Failure("No se pudo reconectar.") }
        } else if args.contains("--eventkit-restored") {
          guard connected, systemEvents != nil else {
            throw Failure("No se recuperó la conexión tras reiniciar.")
          }
        } else if args.contains("--eventkit-revoked") {
          guard !connected, systemEvents == nil, systemDestinations.isEmpty,
            !UserDefaults.standard.bool(forKey: "restoreEventKit")
          else {
            throw Failure("No se retiró la conexión tras la revocación.")
          }
        } else {
          let examples = [
            (8, "Entrenamiento", "Parque del Retiro"),
            (10, "Revisión de diseño", "Estudio"),
            (13, "Comida con Ana", "Mercado de San Miguel"),
            (16, "Preparar el viaje", ""),
          ]
          local = examples.map { hour, title, place in
            var event = Item(
              title,
              at: Calendar.current.date(
                bySettingHour: hour, minute: 0,
                second: 0, of: Date())!)
            event.group = "En este dispositivo"
            event.place = place
            return event
          }
        }
        try "OK".write(to: result, atomically: true, encoding: .utf8)
      } catch {
        try? error.localizedDescription.write(to: result, atomically: true, encoding: .utf8)
      }
    }
  }
#endif
