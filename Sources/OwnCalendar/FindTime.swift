// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI

struct FindTime: View {
  @EnvironmentObject var state: AgendaState
  @Environment(\.dismiss) var dismiss
  @LocalState var day: Date
  @LocalState var duration = 30
  @LocalState var buffer = 0
  @LocalState var title = "Reunión"
  @LocalState var selected: Set<Date> = []
  @LocalState var manual = false
  @LocalState var replyTo = ""
  @LocalState var destination = "Personal"
  @LocalState var ignored: Set<String> = []
  @LocalState var host = ""
  @LocalState var question = "Observaciones"
  @LocalState var brand = ""
  @LocalState var location = ""
  @LocalState var description = ""
  @LocalState var settings = false
  @LocalState var privatePage = false
  @LocalState private var endpoint = ""
  @LocalState private var secret = ""
  @LocalState private var status = ""
  @LocalState private var publishing = false
  @LocalState var capacity = 1
  @LocalState var kind = "booking"
  var body: some View {
    let from = Calendar.current.startOfDay(for: day)
    let to = Calendar.current.date(byAdding: .day, value: 7, to: from)!
    let candidates = state.rows(from.addingTimeInterval(-86400)..<to.addingTimeInterval(172800))
    let groups = Set(candidates.map(\.group)).sorted()
    let slots = openings(
      in: from..<to,
      busy: candidates.filter { !ignored.contains($0.group) },
      minutes: duration, padding: buffer)
    VStack(alignment: .leading, spacing: 12) {
      Text("Buscar hueco").font(.title)
      Text(
        "7 días · Laborables de 9 a 18 · Calendarios que bloquean: \(groups.filter{!ignored.contains($0)}.count) de \(groups.count). No comprueba asistentes externos."
      ).foregroundStyle(.secondary)
      DatePicker("Desde", selection: $day, displayedComponents: .date)
      TextField("Título", text: $title)
      Stepper("Duración \(duration) min", value: $duration, in: 15...480, step: 15)
      Stepper("Margen \(buffer) min", value: $buffer, in: 0...120, step: 5)
      Picker("Página local", selection: $kind) {
        Text("Reserva").tag("booking")
        Text("Sondeo").tag("poll")
        Text("Asistencia").tag("rsvp")
      }.pickerStyle(.segmented)
      HStack {
        Toggle("Solo enlaces individuales", isOn: $privatePage)
        Button("Página y aprobación…") { settings = true }.sheet(isPresented: $settings) {
          Form {
            TextField("Anfitriones", text: $host)
            TextField("Marca", text: $brand)
            TextField("Descripción", text: $description)
            TextField("Lugar o vídeo", text: $location)
            if kind == "booking" {
              TextField("Calendario destino", text: $destination)
              Menu("Calendarios que bloquean") {
                ForEach(groups, id: \.self) { group in
                  Toggle(
                    group,
                    isOn: Binding(
                      get: { !ignored.contains(group) },
                      set: { enabled in
                        if enabled { ignored.remove(group) } else { ignored.insert(group) }
                      }))
                }
              }
              DisclosureGroup("Publicar ocupación en un recurso") {
                Text(
                  "Reemplaza la disponibilidad de esta fuente durante una hora. Solo se envían intervalos y márgenes de los siete días seleccionados. Las demás fechas quedarán bloqueadas."
                )
                TextField("Servidor de reservas", text: $endpoint)
                SecureField("Clave del calendario o sala", text: $secret)
                Button("Publicar intervalos ocupados") {
                  publishing = true
                  Task {
                    defer { publishing = false }
                    do {
                      guard let url = URL(string: endpoint) else {
                        throw Failure("Dirección no válida")
                      }
                      let client = try SyncOrigin(url: url, key: secret)
                      let revision = try await client.publishBusy(
                        candidates.filter { !ignored.contains($0.group) }, range: from..<to,
                        padding: buffer)
                      secret = ""
                      status = "Revisión " + String(revision) + " · " + Date().formatted()
                    } catch { status = error.localizedDescription }
                  }
                }.disabled(publishing || endpoint.isEmpty || secret.isEmpty)
                Text(status)
              }
              TextField("Pregunta", text: $question)
              Toggle("Aprobar manualmente", isOn: $manual)
              TextField("Responder a", text: $replyTo)
              Text(
                "Las solicitudes caducan en una hora. El servicio crea borradores de correo locales."
              )
            }
            Button("Listo") { settings = false }
          }.padding(24).frame(width: 450)
        }
      }
      if kind != "poll" { Stepper("Plazas \(capacity)", value: $capacity, in: 1...1000) }
      let chosen = slots.filter { selected.contains($0.start) && $0.start > Date() }
      List(slots, id: \.start) { slot in
        HStack {
          Toggle(
            "Seleccionar",
            isOn: Binding(
              get: { selected.contains(slot.start) },
              set: { if $0 { selected.insert(slot.start) } else { selected.remove(slot.start) } })
          ).labelsHidden().disabled(slot.start <= Date())
          Text(slot.start, format: .dateTime.weekday().day().month().hour().minute())
          Spacer()
          Button("Crear en local") {
            var item = Item(title, at: slot.start)
            item.end = slot.end
            var next = state.agenda
            next.save(item)
            if state.update(next) { dismiss() }
          }.disabled(title.isEmpty)
        }
      }.overlay { if slots.isEmpty { Text("Sin disponibilidad") } }
      Button("Exportar \(chosen.count) opciones para página local…") {
        let payload: [String: Any] = [
          "profile": [
            "destination": destination, "blocking": groups.filter { !ignored.contains($0) },
            "manual": manual, "replyTo": replyTo, "host": host, "question": question,
            "brand": brand, "location": location, "description": description,
            "zone": TimeZone.current.identifier, "private": privatePage,
            "updated": Int(Date().timeIntervalSince1970),
            "validUntil": Int(Date().timeIntervalSince1970) + 3600,
          ] as [String: Any],
          "kind": kind, "capacity": capacity, "title": title,
          "closes": Int(chosen.map(\.start).max()?.timeIntervalSince1970 ?? 0),
          "slots": chosen.map {
            [Int($0.start.timeIntervalSince1970), Int($0.end.timeIntervalSince1970)]
          },
        ]
        do {
          state.write(try JSONSerialization.data(withJSONObject: payload), name: "pagina.json")
        } catch { state.error = error.localizedDescription }
      }.disabled(
        destination.isEmpty || chosen.isEmpty || chosen.count > 90 || title.isEmpty
          || (kind == "rsvp" && chosen.count != 1))
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 490, height: 620)
  }
}
