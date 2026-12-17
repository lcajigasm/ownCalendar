// SPDX-License-Identifier: MPL-2.0
import Domain
import SwiftUI

struct CommonTimeView: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var day: Date
  @LocalState var people = [Schedule("Yo", group: "Personal")]
  @LocalState var minutes = 30
  @LocalState var margin = 0
  @LocalState var availableOnly = false
  @LocalState var draft: Draft?
  var body: some View {
    let from = Calendar.current.startOfDay(for: day)
    let to = Calendar.current.date(byAdding: .day, value: 1, to: from)!
    let groups = Set(
      state.agenda.localGroups + state.allExternal.map(\.group)
        + state.feeds.entries.filter { $0.issue == nil && $0.last != nil }.map(\.name)
    ).sorted()
    let known = people.map { person in
      var copy = person
      if !groups.contains(person.group ?? "") { copy.group = nil }
      return copy
    }
    let slots = CommonSlot.find(
      from..<to, people: known,
      items: state.rows(from.addingTimeInterval(-86400)..<to.addingTimeInterval(172800)),
      minutes: minutes, margin: margin)
    VStack(alignment: .leading, spacing: 10) {
      Text("Disponibilidad conjunta").font(.title)
      Text(
        "Asigna a cada persona o sala un calendario cargado que represente su disponibilidad. Las horas de jornada y descanso son locales a cada participante. Sin calendario, la disponibilidad es desconocida."
      ).foregroundStyle(.secondary)
      HStack {
        DatePicker("Día", selection: $day, displayedComponents: .date)
        Stepper("\(minutes) min", value: $minutes, in: 15...240, step: 15)
        Stepper("Margen \(margin) min", value: $margin, in: 0...120, step: 5)
      }
      ScrollView {
        ForEach($people) { $person in
          VStack {
            HStack {
              TextField("Nombre", text: $person.name)
              Toggle("Sala", isOn: $person.room)
              Picker("Calendario", selection: $person.group) {
                Text("Sin datos").tag(String?.none)
                ForEach(groups, id: \.self) { Text($0).tag(Optional($0)) }
              }
              Picker("Zona", selection: $person.zone) {
                ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0) }
              }
              Button("Quitar") {
                let id = person.id
                people.removeAll { $0.id == id }
              }.disabled(people.count == 1)
            }
            if !person.room {
              HStack {
                Stepper("Inicio \(person.start)", value: $person.start, in: 0...(person.end - 1))
                Stepper("Fin \(person.end)", value: $person.end, in: (person.start + 1)...23)
                Stepper("Pausa \(person.pause)", value: $person.pause, in: 0...23)
                Stepper("Vuelta \(person.resume)", value: $person.resume, in: 0...23)
              }
            }
            Divider()
          }
        }
      }.frame(height: 150)
      HStack {
        Button("Añadir persona o sala") { people.append(Schedule("")) }
        Toggle("Solo huecos comunes", isOn: $availableOnly)
      }
      List(slots.filter { !availableOnly || $0.available }) { slot in
        HStack {
          Text(slot.window.start, style: .time).bold()
          ForEach(known.indices, id: \.self) { i in
            VStack(alignment: .leading) {
              Text(known[i].name + " · " + slot.statuses[i].rawValue)
              Text(slot.window.start, style: .time).environment(
                \.timeZone, TimeZone(identifier: known[i].zone) ?? .current)
            }.frame(maxWidth: .infinity)
          }
          Button("Preparar") {
            var row = Item("Reunión", at: slot.window.start)
            row.end = slot.window.end
            row.place = people.filter(\.room).map(\.name).joined(separator: ", ")
            row.guests = people.dropFirst().filter { !$0.room }.map(\.name)
            draft = Draft(row: row)
          }.disabled(!slot.available)
        }
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 790, height: 620).sheet(item: $draft) { Editor(draft: $0) }
  }
}
