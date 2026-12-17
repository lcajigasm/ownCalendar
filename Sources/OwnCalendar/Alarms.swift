// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct AlarmFields: View {
  @Binding var row: Item
  var body: some View {
    ForEach(Binding(get: { row.alarms ?? [] }, set: { row.alarms = $0 })) { $alarm in
      HStack {
        Picker("Aviso", selection: $alarm.anchor) {
          ForEach(Alarm.Anchor.allCases, id: \.self) { Text($0.rawValue) }
        }
        if alarm.anchor == .absolute {
          DatePicker("", selection: $alarm.date)
        } else {
          Stepper("\(alarm.minutes) min antes", value: $alarm.minutes, in: -1440...1440, step: 5)
        }
        Button("Quitar") {
          let id = alarm.id
          row.alarms?.removeAll { $0.id == id }
        }
      }
    }
    Button("Otro aviso") {
      row.alarms = (row.alarms ?? []) + [Alarm(.start, minutes: 15, date: row.start)]
    }
  }
}
struct AlarmPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var target = Date().addingTimeInterval(3600)
  @LocalState var invitations = false
  @LocalState var byAccount = false
  @LocalState var account = "Local"
  @LocalState var group = "Personal"
  @LocalState var kind = "evento"
  @LocalState var draft: Draft?
  var plan: AlarmPlan { state.agenda.policy ?? AlarmPlan() }
  func change(_ body: (inout AlarmPlan) -> Void) {
    var value = plan
    body(&value)
    state.edit { $0.policy = value }
  }
  func binding<T>(_ field: WritableKeyPath<AlarmPlan, T>) -> Binding<T> {
    Binding(get: { plan[keyPath: field] }, set: { new in change { $0[keyPath: field] = new } })
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Avisos locales").font(.title)
      if let pending = state.agenda.inbox?.filter({ !$0.processed }), !pending.isEmpty {
        Button("Responder a invitaciones (\(pending.count))") { invitations = true }.sheet(
          isPresented: $invitations
        ) { InvitationsView() }
      }
      Text(
        "Calendario y Recordatorios gestionan sus propios avisos. Las suscripciones y los bloqueos no generan avisos. Si importas una copia local, desactiva uno de los dos avisos."
      ).foregroundStyle(.secondary)
      HStack {
        Toggle("Sonido", isOn: binding(\.sound))
        Toggle("Ocultar títulos", isOn: binding(\.redact))
        if !state.alerts { Button("Activar notificaciones") { state.enableAlerts() } }
      }
      HStack {
        Toggle("Descanso", isOn: binding(\.quiet))
        Stepper("Desde \(plan.quietFrom) h", value: binding(\.quietFrom), in: 0...23)
        Stepper("Hasta \(plan.quietTo) h", value: binding(\.quietTo), in: 0...23)
      }
      HStack {
        Toggle("Cuenta", isOn: $byAccount)
        if byAccount {
          Picker("", selection: $account) {
            ForEach(
              Set(state.agenda.items.compactMap { $0.identity?.account } + ["Local"]).sorted(),
              id: \.self
            ) { Text($0) }
          }
        } else {
          Picker("", selection: $group) {
            ForEach(state.agenda.localGroups, id: \.self) { Text($0) }
          }
        }
        Picker("Tipo", selection: $kind) {
          ForEach(["evento", "día", "tarea", "aniversario"], id: \.self) { Text($0) }
        }
        let key = (byAccount ? account : group) + "/" + kind
        let offset = (byAccount ? plan.accountDefaults?[key] : plan.defaults[key]) ?? -1
        Stepper(
          offset < 0 ? "Sin aviso por defecto" : "\(offset) min antes",
          value: Binding(
            get: { offset },
            set: { value in
              change { policy in
                if byAccount {
                  var defaults = policy.accountDefaults ?? [:]
                  defaults[key] = value
                  policy.accountDefaults = defaults
                } else {
                  policy.defaults[key] = value
                }
              }
            }),
          in: -1...1440)
      }
      HStack {
        DatePicker("Hasta", selection: $target, in: Date()...)
        Button("Silenciar hasta esa fecha") { change { $0.mutedUntil = target } }
        if plan.mutedUntil != nil { Button("Reactivar") { change { $0.mutedUntil = nil } } }
      }
      TimelineView(.everyMinute) { context in
        List(state.agenda.reminders(now: context.date, estimates: state.estimates).prefix(100)) {
          alarm in
          VStack(alignment: .leading) {
            HStack {
              Text(alarm.item.title).bold()
              Text(alarm.date.formatted())
              Spacer()
              CallMenu(item: alarm.item)
            }
            HStack {
              Button("Abrir") {
                draft = Draft(
                  row: alarm.item, original: alarm.item, single: alarm.item.frequency != .once)
              }
              Button("+10 min") { change { $0.snoozed[alarm.id] = Date().addingTimeInterval(600) } }
              Button("Hasta la fecha") { change { $0.snoozed[alarm.id] = target } }
              Button("Descartar") { change { $0.dismissed.insert(alarm.id) } }
              if alarm.item.task {
                Button("Completar") { state.edit { $0.complete(alarm.item, now: Date()) } }
              }
            }
          }
        }
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 680, height: 560).sheet(item: $draft) { Editor(draft: $0) }
  }
}
