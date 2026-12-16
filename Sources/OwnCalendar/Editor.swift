import Automation
import Domain
import SwiftUI

struct Editor: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  let draft: Draft
  @LocalState private var row: Item
  @LocalState private var contactQuery = ""
  @LocalState private var video = false
  @LocalState private var maps = false
  @LocalState private var deleting = false
  init(draft: Draft) {
    self.draft = draft
    _row = StateValue(initialValue: draft.row)
  }
  typealias StateValue = SwiftUI.State<Item>
  func associate(_ person: Person, addresses: [String]) {
    row.linkContact(person.id)
    row.guests = Array(Set(((row.guests ?? []) + addresses).map(ContactLinks.normalized))).sorted()
    contactQuery = ""
  }
  var body: some View {
    VStack {
      Form {
        Section {
          TextField("Título", text: $row.title)
          TextField("Calendario", text: $row.group)
          Toggle("Tarea", isOn: $row.task)
          if draft.original?.task != nil && draft.original?.task != row.task {
            Text(
              "La conversión conserva prioridad, progreso y notas en la copia local. En ICS algunos campos de tarea no tienen equivalente."
            ).foregroundStyle(.orange)
          }
          if row.task {
            TextField(
              "Sección", text: Binding(get: { row.section ?? "" }, set: { row.section = $0 }))
            Stepper(
              "Progreso \(row.progress ?? 0)%",
              value: Binding(get: { row.progress ?? 0 }, set: { row.progress = $0 }), in: 0...100,
              step: 5)
            if row.frequency == .once && row.original == nil {
              Toggle(
                "Sin fecha", isOn: Binding(get: { row.undated == true }, set: { row.undated = $0 }))
            }
            if row.frequency == .once && row.successor == nil {
              Toggle("Completada", isOn: $row.done)
            }
            Stepper("Prioridad \(row.priority)", value: $row.priority, in: 0...9)
          }
        }
        if !row.task || row.undated != true {
          Section {
            if draft.future {
              Text(
                "La serie se dividirá. Las excepciones conservan su horario. Revisa las fechas si cambias la frecuencia."
              )
            }
            Toggle("Todo el día", isOn: $row.allDay)
            if !row.allDay {
              Toggle(
                "Hora flotante",
                isOn: Binding(
                  get: { row.floating == true },
                  set: {
                    row.floating = $0
                    if $0 {
                      row.zone = TimeZone.current.identifier
                      row.arrivalZone = nil
                    }
                  }))
            }
            Picker("Zona horaria", selection: $row.zone) {
              if let id = row.customZoneName { Text("Zona del archivo").tag(id) }
              ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0) }
            }
            DatePicker(
              "Inicio", selection: $row.start,
              displayedComponents: row.allDay ? [.date] : [.date, .hourAndMinute]
            )
            .onChange(of: row.start) { old, new in
              row.end = row.end.addingTimeInterval(new.timeIntervalSince(old))
            }
            if !row.allDay {
              Picker(
                "Llegada",
                selection: Binding(
                  get: { row.arrivalZone ?? "" }, set: { row.arrivalZone = $0.isEmpty ? nil : $0 })
              ) {
                Text("Misma zona").tag("")
                ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0) }
              }
            }
            DatePicker(
              row.allDay ? "Fin exclusivo" : "Fin", selection: $row.end,
              displayedComponents: row.allDay ? [.date] : [.date, .hourAndMinute]
            )
            .environment(
              \.timeZone,
              row.endTimeZone)
            if !draft.single && row.original == nil {
              Picker("Repetición", selection: $row.frequency) {
                ForEach(Frequency.allCases, id: \.self) { Text($0.rawValue) }
              }
              .onChange(of: row.frequency) { _, _ in
                row.byDay = nil
                row.setPositions = nil
                row.recurrenceFilters = nil
                row.lastWeekday = nil
                row.weekStart = nil
              }
              if row.frequency != .once {
                if row.byDay != nil || row.recurrenceFilters != nil {
                  let days =
                    (row.byDay ?? [])
                    + (row.recurrenceFilters ?? [:]).map {
                      $0.key + "=" + $0.value.map(String.init).joined(separator: ",")
                    }.sorted()
                  Text("Días de la serie: " + days.joined(separator: ", "))
                  Button("Quitar selección de días") {
                    row.byDay = nil
                    row.setPositions = nil
                    row.recurrenceFilters = nil
                  }
                }
                if row.task {
                  Toggle(
                    "Repetir tras completar",
                    isOn: Binding(
                      get: { row.afterCompletion == true }, set: { row.afterCompletion = $0 }))
                }
                if row.frequency == .monthly && row.byDay == nil {
                  Toggle(
                    "Último día de la semana elegida del mes",
                    isOn: Binding(
                      get: { row.lastWeekday != nil },
                      set: {
                        row.lastWeekday =
                          $0 ? row.calendar.component(.weekday, from: row.start) : nil
                      }))
                }
                Stepper("Intervalo \(row.interval)", value: $row.interval, in: 1...999)
                Stepper(
                  row.count == 0 ? "Sin límite de repeticiones" : "\(row.count) veces",
                  value: $row.count, in: 0...10000)
              }
            }
            Stepper(
              row.alert < 0 ? "Sin aviso" : "Avisar \(row.alert) min antes", value: $row.alert,
              in: -1...1440)
            AlarmFields(row: $row)
            Toggle(
              "Avisar cuándo salir",
              isOn: Binding(
                get: { row.local.departureMargin != nil },
                set: { row.local.departureMargin = $0 ? 10 : nil }))
            if let margin = row.local.departureMargin {
              Stepper(
                "Margen de salida · \(margin) min",
                value: Binding(
                  get: { row.local.departureMargin ?? 0 }, set: { row.local.departureMargin = $0 }),
                in: 0...180, step: 5)
            }
            if row.local.route != nil {
              Button("Dejar de actualizar el viaje automáticamente") { row.local.route = nil }
            }
            Stepper("Desplazamiento \(row.travel) min", value: $row.travel, in: 0...1440, step: 5)
          }
        }
        Attachments(row: $row)
        Section("Presentación y notas locales") {
          TextField("Estado", text: Binding(get: { row.status ?? "" }, set: { row.status = $0 }))
          TextField("Icono o emoji", text: $row.local.icon)
          Picker("Gráfico", selection: $row.local.graphic) {
            Text("Ninguno").tag("")
            ForEach(
              ["star.fill", "flag.fill", "heart.fill", "airplane", "gift.fill", "briefcase.fill"],
              id: \.self
            ) { Image(systemName: $0).tag($0) }
          }
          Picker("Color", selection: $row.local.color) {
            Text("Automático").tag("")
            ForEach(["Rojo", "Verde", "Azul", "Morado"], id: \.self) { Text($0) }
          }
          TextField("Anotación privada", text: $row.local.annotation, axis: .vertical)
          Toggle("Nota del día", isOn: $row.local.daily)
          Toggle("Adhesiva", isOn: $row.local.sticky)
          Button("Exportar anotación…") {
            state.write(Data(row.local.annotation.utf8), name: "nota.txt")
          }.disabled(row.local.annotation.isEmpty)
        }
        Section {
          TextField(
            "Asistentes (sin enviar)",
            text: Binding(
              get: { (row.guests ?? []).joined(separator: ",") },
              set: { row.guests = $0.components(separatedBy: ",") }))
          TextField(
            "Conferencia",
            text: Binding(get: { row.conference ?? "" }, set: { row.conference = $0 }))
          if !row.task && !row.allDay && !draft.single && !draft.future {
            Button("Videollamadas…") { video = true }.sheet(isPresented: $video) {
              VideoPanel(row: $row)
            }
          }
          if !state.contacts.entries.isEmpty {
            ForEach(
              state.contacts.entries.filter { row.details?.contactIDs?.contains($0.id) == true }
            ) { linked in
              Button("Desvincular " + linked.name) {
                row.details?.contactIDs?.removeAll { $0 == linked.id }
              }
            }
            TextField("Buscar persona o grupo", text: $contactQuery)
            ForEach(state.contacts.suggestions(contactQuery)) { person in
              Menu(person.name) {
                Button("Asociar sin invitar") {
                  row.linkContact(person.id)
                  contactQuery = ""
                }
                if person.group {
                  Button("Añadir grupo") { associate(person, addresses: person.emails) }
                } else {
                  ForEach(person.emails, id: \.self) { email in
                    Button(email) { associate(person, addresses: [email]) }
                  }
                }
              }
            }
          }
          TextField("Lugar", text: $row.place)
          if !row.task { MeetingFields(row: $row, draft: draft) }
          Button("Mapa, viaje y tiempo…") { maps = true }.sheet(isPresented: $maps) {
            LocationPanel(row: $row, input: row.place)
          }
          TextField("Enlace", text: $row.link)
          TextField("Notas", text: $row.notes, axis: .vertical)
          if let linked = try? AttributedString(markdown: row.notes), row.notes.contains("](") {
            Text(linked)
          }
          if let url = meeting(row) { Link("Abrir enlace", destination: url) }
          TextField("Etiquetas", text: $row.tags)
          Toggle("Ocupado", isOn: $row.busy)
          Toggle("Privado", isOn: $row.confidential)
          Toggle("Oculto", isOn: $row.hidden)
        }
      }.formStyle(.grouped).environment(\.timeZone, row.calendar.timeZone)
      HStack {
        if draft.original != nil { Button("Eliminar", role: .destructive) { deleting = true } }
        if !draft.single && !draft.future {
          Button("Guardar borrador") {
            do {
              try state.receiveShared(row)
              dismiss()
            } catch { state.error = error.localizedDescription }
          }
        }
        Button("Guardar plantilla") {
          var copy = row
          Task {
            do {
              if !smoke, let room = try await VideoAccounts.shared.meetings.records()[copy.id],
                room.link == copy.conference
              {
                copy.conference = nil
              }
              copy.id = UUID()
              state.edit { $0.templates.append(copy) }
            } catch { state.error = error.localizedDescription }
          }
        }.disabled(row.title.isEmpty)
        Spacer()
        Button("Cancelar") {
          state.discard(row)
          dismiss()
        }.keyboardShortcut(.cancelAction)
        Button("Guardar") {
          var next = state.agenda
          var item = next.tagged(row)
          if !item.task {
            item.undated = nil
            item.afterCompletion = nil
          }
          if item.allDay {
            let c = item.calendar
            item.start = c.startOfDay(for: item.start)
            item.end = max(
              c.startOfDay(for: item.end), c.date(byAdding: .day, value: 1, to: item.start)!)
          }
          if let old = draft.original {
            if draft.future {
              do { try next.split(old, future: item) } catch {
                state.error = error.localizedDescription
                return
              }
            } else {
              next.replace(old, with: item, single: draft.single)
            }
          } else {
            next.save(item)
            if let source = draft.source, !source.isEmpty, !item.confidential {
              next.suggestions =
                [source] + Array((next.suggestions ?? []).filter { $0 != source }.prefix(4))
            }
          }
          if state.update(next, closing: row.id) { dismiss() }
        }.keyboardShortcut(.defaultAction).disabled(
          row.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || row.group.isEmpty
            || row.end <= row.start)
      }.padding()
    }.frame(width: 530, height: 590)
      .onChange(of: row) { _, new in if !draft.single && !draft.future { state.draft(new) } }
      .interactiveDismissDisabled(row != draft.row)
      .confirmationDialog(
        draft.future
          ? "Eliminar desde aquí, incluidas las excepciones futuras"
          : draft.single ? "Eliminar esta aparición" : "Eliminar elemento y sus repeticiones",
        isPresented: $deleting, titleVisibility: .visible
      ) {
        Button("Eliminar", role: .destructive) {
          if let old = draft.original {
            if draft.future {
              var next = state.agenda
              do {
                try next.split(old, future: nil)
                guard state.update(next) else { return }
              } catch {
                state.error = error.localizedDescription
                return
              }
            } else {
              state.edit { $0.replace(old, with: nil, single: draft.single) }
            }
            state.discard(row)
            dismiss()
          }
        }
      } message: {
        Text(
          "Las salas remotas seguirán activas. Si quieres cancelarlas, hazlo en Videollamadas antes de eliminar la cita."
        )
      }
  }
}
