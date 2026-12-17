// SPDX-License-Identifier: MPL-2.0
import CalendarUI
import Domain
import SwiftUI

struct MirrorPanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var rule: Mirror
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Bloqueos locales").font(.title)
      if rule.origin == nil {
        TextField("Calendario de origen", text: $rule.source)
        TextField("Filtrar por texto o etiqueta", text: $rule.query)
      } else {
        Text("Solo este elemento o su serie")
      }
      TextField("Calendario de destino", text: $rule.destination)
      Stepper(
        "Margen a cada lado · \(rule.padding) min", value: $rule.padding, in: 0...360, step: 5)
      Toggle("Mostrar el título de las citas no privadas", isOn: $rule.title)
      Toggle("Mostrar también su ubicación", isOn: $rule.location)
      Text(
        "Por defecto se muestra Ocupado. Se excluyen notas, asistentes y enlaces. Al borrar la cita o la regla desaparece el bloqueo."
      ).foregroundStyle(.secondary)
      Button("Añadir regla") {
        state.edit { $0.mirrors = ($0.mirrors ?? []) + [rule] }
        rule = Mirror()
      }.disabled(rule.source.isEmpty || rule.destination.isEmpty || rule.source == rule.destination)
      List(state.agenda.mirrors ?? []) { entry in
        HStack {
          Text(entry.source + " → " + entry.destination)
          Spacer()
          Button("Quitar") { state.edit { $0.mirrors?.removeAll { $0.id == entry.id } } }
        }
      }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 490, height: 530)
  }
}
struct ReplacePanel: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  let ids: Set<UUID>
  @LocalState var needle = ""
  @LocalState var replacement = ""
  var body: some View {
    let matches = state.agenda.items.filter { ids.contains($0.id) }.compactMap { old in
      old.replacing(needle, with: replacement).map { (old, $0) }
    }
    VStack(alignment: .leading, spacing: 14) {
      Text("Reemplazar en resultados").font(.title)
      Text(
        "Se incluyen series completas y se excluyen orígenes de solo lectura. Puedes deshacer la operación con ⌘Z."
      )
      TextField("Encontrar", text: $needle)
      TextField("Sustituir por", text: $replacement)
      List(matches, id: \.0.id) { old, new in
        VStack(alignment: .leading) {
          Text([old.title, old.notes, old.place, old.tags].joined(separator: " · ")).strikethrough()
            .foregroundStyle(.secondary)
          Text([new.title, new.notes, new.place, new.tags].joined(separator: " · "))
        }
      }
      HStack {
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        Button("Aplicar \(matches.count) cambios") {
          var next = state.agenda
          for pair in matches { next.save(pair.1) }
          if state.update(next) { dismiss() }
        }.disabled(matches.isEmpty)
      }
    }.padding(24).frame(width: 560, height: 480)
  }
}
struct AgendaTable: View {
  @EnvironmentObject var state: AgendaState
  let rows: [Item]
  let open: (Item) -> Void
  @LocalState var grouping = false
  @LocalState var ascending = true
  @LocalState var byTitle = false
  var body: some View {
    let groups = Dictionary(grouping: rows) { grouping ? $0.group : "Todos" }
    VStack {
      HStack {
        Toggle("Agrupar por calendario", isOn: $grouping)
        Spacer()
        Button(byTitle ? "Título" : "Fecha") { byTitle.toggle() }
        Button(ascending ? "Ascendente" : "Descendente") { ascending.toggle() }
      }
      List {
        ForEach(groups.keys.sorted(), id: \.self) { name in
          let entries = groups[name] ?? []
          let sorted = entries.sorted { a, b in
            byTitle
              ? a.title.localizedStandardCompare(b.title) == .orderedAscending : a.start < b.start
          }
          Section(
            "\(name) · \(entries.count) elementos · \(Int(entries.reduce(0.0){$0+$1.end.timeIntervalSince($1.start)}/60)) min"
          ) {
            ForEach(ascending ? sorted : Array(sorted.reversed()), id: \.key) { item in
              if let trip = item.journey(state.estimates[item.key]) {
                TravelLabel(trip: trip, title: item.title)
                  .font(.callout).padding(5).frame(maxWidth: .infinity, alignment: .leading)
                  .background(.blue.opacity(0.1))
              }
              Button {
                open(item)
              } label: {
                let ink = CalendarInk.event(item, in: state.agenda)
                let schedule = ScheduleFormat(state.agenda.preferences ?? Preferences())
                HStack(spacing: 12) {
                  Text(item.start, format: .dateTime.weekday().day().month()).fontWeight(.medium)
                    .frame(width: 105, alignment: .leading)
                  Text(item.allDay ? schedule.allDay : schedule.time(item.start))
                    .monospacedDigit().foregroundStyle(.secondary).frame(
                      width: 90, alignment: .leading)
                  Capsule().fill(ink).frame(width: 3, height: 23)
                  Text(item.title).fontWeight(.medium).lineLimit(1).frame(
                    maxWidth: .infinity, alignment: .leading)
                  Text(item.group).lineLimit(1).padding(.horizontal, 9).padding(.vertical, 3)
                    .background(ink.opacity(0.14), in: Capsule())
                  Text("\(Int(item.end.timeIntervalSince(item.start)/60)) min").monospacedDigit()
                    .foregroundStyle(.secondary).frame(width: 74, alignment: .trailing)
                }.padding(.vertical, 4).contentShape(Rectangle())
                  .accessibilityElement(children: .ignore).accessibilityLabel(schedule.title(item))
                  .accessibilityValue(schedule.interval(item) + " · " + item.group)
              }.buttonStyle(.plain)
            }
          }
        }
      }
    }
  }
}

struct TravelLabel: View {
  let trip: DateInterval
  let title: String
  var body: some View {
    let start = trip.start.formatted()
    let end = trip.end.formatted(date: .omitted, time: .shortened)
    let summary: String = "Viaje · \(start) – \(end) · \(title)"
    Label(summary, systemImage: "map")
  }
}
