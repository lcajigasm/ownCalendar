// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI

@MainActor final class GraphSession: ObservableObject {
  @Published private(set) var snapshot: GraphAgenda?
  @Published private(set) var busy = false
  @Published private(set) var message = ""
  @Published private(set) var login: DesktopLogin?
  private var client: GraphClient?
  private var mailbox = ""
  private var tasks = false
  private var rooms = false
  func disconnect(_ state: AgendaState) {
    snapshot = nil
    state.graphSource = nil
    client = nil
    mailbox = ""
    message = ""
  }
  func connect(_ state: AgendaState, id: String, mailbox: String, tasks: Bool, rooms: Bool) async {
    guard !smoke, !busy, login == nil else { return }
    disconnect(state)
    let flow = DesktopLogin(.microsoft(rooms: rooms, delegated: !mailbox.isEmpty))
    login = flow
    defer { login = nil }
    do {
      let token = try await flow.authorize(clientID: id, secret: "", tasks: tasks) {
        NSWorkspace.shared.open($0)
      }
      login = nil
      self.mailbox = mailbox
      self.tasks = tasks
      self.rooms = rooms
      client = GraphClient(token: token)
      await update(state)
    } catch is CancellationError { message = "Autorización cancelada" } catch {
      message = error is Failure ? error.localizedDescription : "No se pudo iniciar sesión"
    }
  }
  func update(_ state: AgendaState) async {
    guard !smoke, !busy, let client else { return }
    busy = true
    defer { busy = false }
    do {
      let data = try await client.read(
        previous: snapshot, delegate: mailbox, tasks: tasks, rooms: rooms)
      snapshot = data
      state.graphSource = ReadOnlySource(data.dated, origin: "Microsoft 365", updated: Date())
      message =
        data.restricted.isEmpty ? "" : "Sin acceso a " + data.restricted.joined(separator: ", ")
    } catch GraphError.denied {
      disconnect(state)
      message = "El calendario no está disponible. Comprueba el buzón y los permisos delegados."
    } catch GraphError.unauthorized {
      disconnect(state)
      message = "La sesión ha caducado o cambió la cuenta. Conecta de nuevo."
    } catch {
      if snapshot == nil { self.client = nil }
      message =
        (error is Failure ? error.localizedDescription : "No se pudo leer Microsoft Graph.")
        + (snapshot == nil ? "" : " Se conserva la última lectura.")
    }
  }
  #if DEBUG && SWIFT_PACKAGE
    func preview() async throws {
      guard smoke else { return }
      let demo = GraphClient(token: "sample") { request in
        let json: String
        switch request.url?.lastPathComponent {
        case "me": json = #"{"id":"demo"}"#
        case "delta":
          json =
            #"{"value":[{"id":"1","subject":"Revisión con el equipo","start":{"dateTime":"2026-12-16T08:30:00","timeZone":"UTC"},"end":{"dateTime":"2026-12-16T09:30:00","timeZone":"UTC"},"onlineMeeting":{"joinUrl":"https://teams.microsoft.com/l/meetup-join/demo"}},{"id":"2","subject":"Planificación trimestral","start":{"dateTime":"2026-12-17T09:00:00","timeZone":"UTC"},"end":{"dateTime":"2026-12-17T10:00:00","timeZone":"UTC"}}],"@odata.deltaLink":"https://graph.microsoft.com/v1.0/me/calendarView/delta?demo"}"#
        case "lists": json = #"{"value":[{"id":"t","displayName":"Entregas"}]}"#
        case "tasks":
          json =
            #"{"value":[{"id":"1","title":"Enviar el contrato","status":"notStarted","dueDateTime":{"dateTime":"2026-12-17T00:00:00","timeZone":"UTC"}},{"id":"2","title":"Reservar la sala para enero","status":"inProgress"}]}"#
        default:
          json =
            #"{"value":[{"id":"a","displayName":"Sala Atlántico","capacity":8},{"id":"b","displayName":"Sala Pacífico","capacity":12}]}"#
        }
        return (200, Data(json.utf8))
      }
      snapshot = try await demo.read(
        tasks: true, rooms: true, now: Date(timeIntervalSince1970: 1_797_379_200))
    }
  #endif
}

struct GraphPanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var model: GraphSession
  @LocalState private var id = ""
  @LocalState private var mailbox = ""
  @LocalState private var tasks = false
  @LocalState private var rooms = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Microsoft 365 y Outlook").font(.title2.bold())
      if let data = model.snapshot {
        HStack {
          Text(data.mailbox == "me" ? "Calendario principal" : data.mailbox)
          Spacer()
          Button("Actualizar") { Task { await model.update(state) } }
          Button("Desconectar") { model.disconnect(state) }
        }
        Text(
          data.rebuilt
            ? "Lectura completa · ±365 días" : "Calendario actualizado por cambios · ±365 días"
        ).foregroundStyle(.secondary)
        List {
          Section("Citas · \(data.events.count)") {
            ForEach(data.events) { item in
              HStack {
                Text(item.title)
                Spacer()
                if let raw = item.conference, let url = URL(string: raw), url.scheme == "https",
                  let host = url.host,
                  ["teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft"].contains(host)
                {
                  Link("Teams", destination: url)
                }
                Text(
                  item.start.formatted(
                    date: .abbreviated, time: item.allDay ? .omitted : .shortened))
              }
            }
          }
          ForEach(data.lists) { list in
            Section("To Do · " + list.displayName) {
              ForEach(data.tasks.filter { $0.identity?.collection == list.id }) { task in
                HStack {
                  Text(task.title)
                  Spacer()
                  if task.undated != true {
                    Text(task.start.formatted(date: .abbreviated, time: .omitted))
                  }
                }
              }
            }
          }
          if !data.rooms.isEmpty {
            Section("Directorio de salas") {
              ForEach(data.rooms) { room in
                HStack {
                  Text(room.displayName)
                  Spacer()
                  if let capacity = room.capacity { Text("\(capacity) plazas") }
                }
              }
            }
          }
        }.frame(height: 330)
      } else if let login = model.login {
        Text("Completa la autorización en el navegador. La espera termina en tres minutos.")
        Button("Cancelar autorización") { login.cancel() }
      } else {
        Text(
          "Para sincronizar sin credenciales de desarrollador, añade la cuenta a Calendario de Apple y usa la conexión del Mac."
        ).fixedSize(horizontal: false, vertical: true)
        Button(
          state.systemEvents == nil ? "Conectar con Calendario de Apple" : "Ver agenda sincronizada"
        ) {
          dismiss()
          if !state.connected {
            Task { await state.connect() }
          } else if state.systemEvents == nil {
            state.error = "Activa Calendarios en Ajustes del Sistema → Privacidad y seguridad."
          }
        }.disabled(state.connecting)
        Divider()
        Text("Acceso avanzado").font(.headline)
        Text(
          "Solo lectura con User.Read y Calendars.Read. Registra http://localhost en tu cliente público de escritorio."
        )
        TextField("ID de aplicación de Microsoft Entra", text: $id)
        TextField("Buzón delegado opcional · correo o identificador", text: $mailbox)
        if !mailbox.isEmpty {
          Text("Requiere Calendars.Read.Shared. Se leerá el calendario del buzón indicado.")
        }
        Toggle("Incluir mis listas de To Do · Tasks.Read", isOn: $tasks)
        Toggle("Consultar el directorio de salas · Place.Read.All", isOn: $rooms)
        Text(
          "Los datos y el token se mantienen en memoria hasta desconectar o salir. El navegador responderá por un puerto local temporal."
        ).foregroundStyle(.secondary)
        Button("Iniciar sesión con Microsoft") {
          let user = mailbox.trimmingCharacters(in: .whitespacesAndNewlines)
          let app = id.trimmingCharacters(in: .whitespacesAndNewlines)
          mailbox = ""
          Task { await model.connect(state, id: app, mailbox: user, tasks: tasks, rooms: rooms) }
        }.disabled(id.isEmpty)
      }
      if !model.message.isEmpty { Text(model.message) }
      HStack {
        if model.busy { ProgressView().controlSize(.small) }
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction).disabled(model.login != nil)
      }
    }.padding(24).frame(width: 640).disabled(model.busy).interactiveDismissDisabled(
      model.busy || model.login != nil)
  }
}
