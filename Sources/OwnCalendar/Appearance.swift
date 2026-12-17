// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct AppearancePanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var value: Preferences
  var body: some View {
    Form {
      Section("Intervalo") {
        Stepper("\(value.days) días por semana", value: $value.days, in: 1...14)
        Stepper(
          value.weeks == 0 ? "Mes natural" : "Mes de \(value.weeks) semanas", value: $value.weeks,
          in: 0...8)
        Stepper(
          value.quarterWeeks == 0
            ? "Trimestre natural" : "Trimestre de \(value.quarterWeeks) semanas",
          value: $value.quarterWeeks, in: 0...16)
        Picker("Primer día", selection: $value.firstWeekday) {
          ForEach(1...7, id: \.self) { Text(value.calendar.weekdaySymbols[$0 - 1]) }
        }
        Toggle("Empezar en la fecha seleccionada", isOn: $value.mobile)
        Toggle("Mostrar fines de semana", isOn: $value.weekends)
        Toggle("Números de semana", isOn: $value.numbers)
        Picker("Región", selection: $value.region) {
          Text("Sistema").tag("")
          ForEach(["es_ES", "en_US", "en_GB", "fr_FR", "de_DE"], id: \.self) { Text($0) }
        }
        Picker("Formato de hora", selection: $value.clock) {
          Text("Automático").tag(nil as Preferences.Clock?)
          Text("12 h · AM/PM").tag(Optional(Preferences.Clock.twelve))
          Text("24 h").tag(Optional(Preferences.Clock.twentyFour))
        }
      }
      Section("Aspecto") {
        Picker("Tema", selection: $value.theme) {
          ForEach(["Sistema", "Claro", "Oscuro", "Mixto"], id: \.self) { Text($0) }
        }
        Picker("Resalte", selection: $value.accent) {
          ForEach(["Azul", "Rojo", "Verde", "Morado"], id: \.self) { Text($0) }
        }
        Stepper("Texto de las citas · \(value.size) pt", value: $value.size, in: 10...24)
        Stepper("Margen de celda · \(value.density) pt", value: $value.density, in: 1...10)
        Toggle("Mostrar hora final", isOn: $value.showEnd)
        Toggle("Mostrar insignias", isOn: $value.showBadges)
        Toggle("Mostrar rechazados", isOn: $value.declined)
        Toggle("Combinar coincidencias visuales", isOn: $value.combine)
        Toggle("Fecha en el Dock", isOn: $value.dock)
      }
      HStack {
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        Button("Aplicar") {
          state.edit { $0.preferences = value }
          dismiss()
        }.keyboardShortcut(.defaultAction)
      }
    }.formStyle(.grouped).frame(width: 490, height: 590)
  }
}
extension Workspace {
  var settings: Preferences { state.agenda.preferences ?? Preferences() }
  func interval(_ day: Date) -> Range<Date> {
    let base = period.range(day)
    let c = settings.calendar
    let weekStart = c.dateInterval(of: .weekOfYear, for: day)?.start ?? day
    let start = settings.mobile ? c.startOfDay(for: day) : weekStart
    switch period {
    case .list where continuous: return weekStart..<c.date(byAdding: .day, value: 7, to: weekStart)!
    case .week: return start..<c.date(byAdding: .day, value: settings.days, to: start)!
    case .month, .quarter:
      let weeks = period == .month ? settings.weeks : settings.quarterWeeks
      guard weeks > 0 || settings.mobile else { return base }
      let fixed = c.dateInterval(of: .weekOfYear, for: base.lowerBound)!.start
      let anchor = settings.mobile ? start : fixed
      return anchor..<c.date(
        byAdding: .day, value: 7 * (weeks > 0 ? weeks : period == .month ? 5 : 13), to: anchor)!
    default: return base
    }
  }
  func dock() {
    guard !smoke else { return }
    NSApp.dockTile.badgeLabel =
      settings.dock ? String(Calendar.current.component(.day, from: Date())) : nil
  }
}
