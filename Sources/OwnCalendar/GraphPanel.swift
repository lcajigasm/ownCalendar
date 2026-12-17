// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI

@MainActor final class GraphSession: ObservableObject {
  struct Connection {
    let client: GraphClient
    let tasks: Bool
    let rooms: Bool
  }
  @Published var book = AccountBook<Connection, GraphAgenda>()
  @Published private var sample: GraphAgenda?
  var snapshot: GraphAgenda? { book.current?.snapshot ?? sample }
  private let vault = LoginVault("Graph")
  @Published private(set) var pending = [SavedLogin]()
  private var started = false
  func restore(_ state: AgendaState, retry: Bool = false) async {
    guard !smoke, !busy, login == nil, !started || retry else { return }
    started = true
    busy = true
    defer { busy = false }
    do {
      pending = try vault.read().filter { saved in !book.entries.contains { $0.id == saved.id } }
    } catch {
      message = "Desbloquea el Llavero y vuelve a intentarlo."
      started = false
      return
    }
    for saved in pending {
      do {
        let token = try await vault.renew(saved, google: false)
        let mailbox = saved.id.last ?? "me"
        await update(
          state,
          new: Connection(
            client: GraphClient(token: token), tasks: saved.tasks, rooms: saved.rooms),
          delegate: mailbox == "me" ? "" : mailbox, selection: saved.calendars, restoring: saved)
      } catch {
        message = "No se pudo renovar la sesión. Reintenta o vuelve a autorizar la cuenta."
      }
    }
  }

  func forget(_ id: [String]) -> Bool {
    do {
      try vault.set(nil, for: id)
      pending.removeAll { $0.id == id }
      return true
    } catch {
      message = "No se pudo eliminar la cuenta del Llavero."
      return false
    }
  }

  func savePreferences(refresh: String? = nil) {
    guard let entry = book.current else { return }
    do {
      let previous = try vault.read().first { $0.id == entry.id }
      guard let grant = refresh ?? previous?.refresh else {
        message = "Sesión temporal. Vuelve a autorizar para mantener la conexión."
        return
      }
      let data = entry.snapshot
      let record = SavedLogin(
        id: entry.id, label: entry.label, refresh: grant,
        tasks: entry.client.tasks, rooms: entry.client.rooms, calendars: data.selectedIDs,
        visible: entry.visible)
      try vault.set(record, for: entry.id)
      pending.removeAll { $0.id == entry.id }
    } catch { message = "No se pudo guardar la sesión en el Llavero." }
  }

  func disconnect(_ state: AgendaState) {
    guard let id = book.selection, smoke || forget(id) else { return }
    book.disconnect()
    state.graphSources = book.sources
    message = ""
  }
  @Published private(set) var busy = false
  @Published var message = ""
  @Published private(set) var login: DesktopLogin?
  func connect(_ state: AgendaState, id: String, mailbox: String, tasks: Bool, rooms: Bool) async {
    guard !smoke, !busy, login == nil else { return }
    message = ""
    let flow = DesktopLogin(.microsoft(rooms: rooms, delegated: !mailbox.isEmpty))
    login = flow
    defer { login = nil }
    do {
      let token = try await flow.authorize(clientID: id, secret: "", tasks: tasks) {
        NSWorkspace.shared.open($0)
      }
      login = nil
      await update(
        state, new: Connection(client: GraphClient(token: token), tasks: tasks, rooms: rooms),
        delegate: mailbox, refresh: flow.refreshToken)
    } catch is CancellationError { message = "Autorización cancelada" } catch {
      message = error is Failure ? error.localizedDescription : "No se pudo iniciar sesión"
    }
  }
  func update(
    _ state: AgendaState, new: Connection? = nil, delegate: String = "",
    selection: Set<String>? = nil, refresh: String? = nil, restoring: SavedLogin? = nil
  ) async {
    guard !smoke, !busy || restoring != nil, var connection = new ?? book.current?.client else {
      return
    }
    busy = true
    defer { busy = restoring != nil }
    let old = new == nil ? snapshot : nil
    let mailbox = old.map { $0.mailbox == "me" ? "" : $0.mailbox } ?? delegate
    do {
      if old != nil, let id = book.selection,
        let saved = try vault.read().first(where: { $0.id == id })
      {
        let token = try await vault.renew(saved, google: false)
        connection = Connection(
          client: GraphClient(token: token), tasks: saved.tasks, rooms: saved.rooms)
      }
      let data = try await connection.client.read(
        previous: old, delegate: mailbox, tasks: connection.tasks, rooms: connection.rooms,
        selectedIDs: selection ?? old?.selectedIDs ?? ["me"])
      let label = data.label + (data.mailbox == "me" ? "" : " → " + data.mailbox)
      if let restoring, restoring.id != [data.account, data.mailbox] {
        throw Failure("La cuenta ha cambiado")
      }
      book.save(
        id: [data.account, data.mailbox], label: label, client: connection,
        snapshot: data, items: data.dated, origin: "Microsoft 365")
      if let restoring { book.show(restoring.visible) }
      state.graphSources = book.sources
      message =
        data.restricted.isEmpty ? "" : "Sin acceso a " + data.restricted.joined(separator: ", ")
      savePreferences(refresh: refresh)
    } catch GraphError.denied {
      message = "El calendario no está disponible. Comprueba el buzón y los permisos delegados."
    } catch GraphError.unauthorized {
      message = "La sesión ha caducado o cambió la cuenta. Conecta de nuevo."
    } catch {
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
      sample = try await demo.read(
        tasks: true, rooms: true, now: Date(timeIntervalSince1970: 1_797_379_200))
    }
  #endif
}

struct GraphPanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var model: GraphSession
  private let id = Bundle.main.object(forInfoDictionaryKey: "OwnMicrosoftClientID") as? String ?? ""
  @LocalState private var mailbox = ""
  @LocalState private var tasks = false
  @LocalState private var rooms = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Microsoft 365 y Outlook").font(.title2.bold())
      AccountControls(book: $model.book, message: $model.message) {
        state.graphSources = model.book.sources
        model.savePreferences()
      }
      .disabled(model.login != nil)

      if !model.pending.isEmpty {
        Menu("Cuentas pendientes · \(model.pending.count)") {
          Button("Reintentar conexión") { Task { await model.restore(state, retry: true) } }
          ForEach(model.pending) { saved in
            Button("Desconectar " + saved.label) { _ = model.forget(saved.id) }
          }
        }.disabled(model.login != nil)
      }
      if let data = model.snapshot {
        HStack {
          if data.mailbox == "me" {
            CalendarChoices(
              choices: [("me", "Calendario principal", nil)]
                + data.folders.map { ($0.id, $0.name, nil) }, selected: data.selectedIDs
            ) { ids in
              Task { await model.update(state, selection: ids) }
            }
          } else {
            Text(data.mailbox)
          }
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
        if id.isEmpty {
          Text(
            "Esta versión no incluye el acceso directo a Microsoft. Si ya tienes la cuenta en macOS, puedes usar Calendario de Apple."
          )
          .fixedSize(horizontal: false, vertical: true)
        } else {
          Text("Acceso de solo lectura. Se abrirá el navegador para autorizar tu cuenta.")
          TextField("Buzón delegado opcional · correo o identificador", text: $mailbox)
          if !mailbox.isEmpty {
            Text("Requiere Calendars.Read.Shared. Se leerá el calendario del buzón indicado.")
          }
          Toggle("Incluir mis listas de To Do · Tasks.Read", isOn: $tasks).disabled(
            !mailbox.isEmpty)
          Toggle("Consultar el directorio de salas · Place.Read.All", isOn: $rooms)
          Text(
            "El Llavero guarda el permiso de renovación en este Mac. Desconectar lo elimina. Los eventos y las tareas se mantienen en memoria."
          ).foregroundStyle(.secondary)
          Button("Iniciar sesión con Microsoft") {
            let user = mailbox.trimmingCharacters(in: .whitespacesAndNewlines)
            mailbox = ""
            Task {
              await model.connect(
                state, id: id, mailbox: user, tasks: user.isEmpty && tasks, rooms: rooms)
            }
          }
        }
        Divider()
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
