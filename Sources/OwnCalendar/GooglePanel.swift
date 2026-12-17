// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI

@MainActor final class GoogleSession: ObservableObject {
  struct Connection {
    let client: GoogleClient
    let tasks: Bool
  }
  @Published var book = AccountBook<Connection, GoogleAgenda>()
  @Published private var sample: GoogleAgenda?
  var snapshot: GoogleAgenda? { book.current?.snapshot ?? sample }
  private let vault = LoginVault("Google")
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
        let token = try await vault.renew(saved, google: true)
        await load(
          state, token: token, selection: saved.calendars, tasks: saved.tasks, restoring: saved)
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
        tasks: entry.client.tasks, rooms: false,
        calendars: Set([data.calendar.id] + data.additional.map { $0.calendar.id }),
        visible: entry.visible)
      try vault.set(record, for: entry.id)
      pending.removeAll { $0.id == entry.id }
    } catch { message = "No se pudo guardar la sesión en el Llavero." }
  }

  func disconnect(_ state: AgendaState) {
    guard let id = book.selection, smoke || forget(id) else { return }
    book.disconnect()
    state.googleSources = book.sources
    message = ""
  }
  @Published private(set) var busy = false
  @Published var message = ""
  @Published private(set) var login: DesktopLogin?
  func authorize(_ state: AgendaState, id: String, secret: String, tasks: Bool) async {
    guard !smoke, !busy, login == nil else { return }
    let flow = DesktopLogin()
    login = flow
    message = ""
    defer { login = nil }
    do {
      let token = try await flow.authorize(clientID: id, secret: secret, tasks: tasks) {
        NSWorkspace.shared.open($0)
      }
      login = nil
      await load(state, token: token, tasks: tasks, refresh: flow.refreshToken)
    } catch is CancellationError {
      message = "Autorización cancelada"
    } catch {
      message = error is Failure ? error.localizedDescription : "No se completó el inicio de sesión"
    }
  }
  func load(
    _ state: AgendaState, token: String? = nil, selection: Set<String>? = nil, tasks: Bool = false,
    refresh: String? = nil, restoring: SavedLogin? = nil
  ) async {
    guard !smoke, !busy || restoring != nil else { return }
    busy = true
    defer { busy = restoring != nil }
    guard
      var connection = token.map({
        Connection(client: GoogleClient(token: $0), tasks: tasks)
      }) ?? book.current?.client
    else { return }
    let old = token == nil ? snapshot : nil
    let selected =
      selection ?? old.map { Set([$0.calendar.id] + $0.additional.map { $0.calendar.id }) }
    do {
      if old != nil, let id = book.selection,
        let saved = try vault.read().first(where: { $0.id == id })
      {
        let token = try await vault.renew(saved, google: true)
        connection = Connection(client: GoogleClient(token: token), tasks: saved.tasks)
      }
      let value = try await connection.client.read(
        previous: old, selectedIDs: selected, tasks: connection.tasks)
      if let restoring, restoring.id != [value.account] { throw Failure("La cuenta ha cambiado") }
      book.save(
        id: [value.account], label: value.account, client: connection,
        snapshot: value, items: value.dated, origin: "Google")
      if let restoring { book.show(restoring.visible) }
      state.googleSources = book.sources
      message = ""
      savePreferences(refresh: refresh)
    } catch GoogleError.unauthorized {
      message = "La sesión ha caducado o la cuenta ha cambiado. Conecta de nuevo."
    } catch GoogleError.denied {
      message = "Acceso denegado. Revisa los permisos de lectura de Calendar y Tasks."
    } catch {
      message =
        (error is Failure ? error.localizedDescription : "No se pudo leer Google.")
        + (snapshot == nil ? "" : " Se conserva la última lectura.")
    }
  }

  #if DEBUG && SWIFT_PACKAGE
    func preview() async throws {
      guard smoke else { return }
      let demo = GoogleClient(token: "sample") { request in
        let json: String
        switch request.url?.lastPathComponent {
        case "calendarList":
          json =
            ##"{"items":[{"id":"demo","summary":"Estudio","primary":true,"backgroundColor":"#4388ef","accessRole":"owner"},{"id":"shared","summary":"Equipo","accessRole":"reader"}]} "##
        case "events":
          json =
            #"{"items":[{"id":"1","summary":"Revisión de diseño","start":{"dateTime":"2026-12-16T09:00:00+01:00"},"end":{"dateTime":"2026-12-16T10:00:00+01:00"},"hangoutLink":"https://meet.google.com/abc-defg-hij"},{"id":"2","summary":"Taller de fotografía","start":{"date":"2026-12-17"},"end":{"date":"2026-12-18"}}],"nextSyncToken":"demo"}"#
        case "lists": json = #"{"items":[{"id":"p","title":"Proyecto de invierno"}]}"#
        default:
          json =
            #"{"items":[{"id":"1","title":"Preparar entrega","due":"2026-12-18T00:00:00Z"},{"id":"2","title":"Revisar las ilustraciones","parent":"1"},{"id":"3","title":"Confirmar la imprenta","parent":"1"}]}"#
        }
        return (200, Data(json.utf8))
      }
      sample = try await demo.read(tasks: true, now: Date(timeIntervalSince1970: 1_797_379_200))
    }
  #endif
}

struct GooglePanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var model: GoogleSession
  private let id = Bundle.main.object(forInfoDictionaryKey: "OwnGoogleClientID") as? String ?? ""
  private let secret =
    Bundle.main.object(forInfoDictionaryKey: "OwnGoogleDesktopSecret") as? String ?? ""
  @LocalState private var tasks = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Google Calendar y Tasks").font(.title2.bold())
      AccountControls(book: $model.book, message: $model.message) {
        state.googleSources = model.book.sources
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
          CalendarChoices(
            choices: data.calendars.map { ($0.id, $0.name, $0.backgroundColor) },
            selected: Set([data.calendar.id] + data.additional.map { $0.calendar.id })
          ) { ids in
            Task { await model.load(state, selection: ids) }
          }
          Button("Actualizar") { Task { await model.load(state) } }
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
                  url.host == "meet.google.com"
                {
                  Link("Meet", destination: url)
                }
                Text(
                  item.start.formatted(
                    date: .abbreviated, time: item.allDay ? .omitted : .shortened))
              }
            }
          }
          ForEach(data.lists) { list in
            Section(list.title) {
              ForEach(data.tasks.filter { $0.identity?.collection == list.id }) { task in
                HStack {
                  if task.parent != nil {
                    Image(systemName: "arrow.turn.down.right").accessibilityLabel("Subtarea")
                  }
                  VStack(alignment: .leading) {
                    Text(task.title)
                    if let id = task.parent, let parent = data.tasks.first(where: { $0.id == id }) {
                      Text(parent.title).font(.caption).foregroundStyle(.secondary)
                    }
                  }
                  Spacer()
                  if task.undated != true {
                    Text(task.start.formatted(date: .abbreviated, time: .omitted))
                  }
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
            "Esta versión no incluye el acceso directo a Google. Si ya tienes la cuenta en macOS, puedes usar Calendario de Apple."
          )
          .fixedSize(horizontal: false, vertical: true)
        } else {
          Text("Acceso de solo lectura. Se abrirá el navegador para autorizar tu cuenta.")
          Toggle("Incluir todas las listas de Google Tasks", isOn: $tasks)
          Text(
            "El Llavero guarda el permiso de renovación en este Mac. Desconectar lo elimina. Los eventos y las tareas se mantienen en memoria."
          ).foregroundStyle(.secondary)
          Button("Iniciar sesión con Google") {
            Task { await model.authorize(state, id: id, secret: secret, tasks: tasks) }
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

struct AccountControls<Client, Snapshot>: View {
  @Binding var book: AccountBook<Client, Snapshot>
  @Binding var message: String
  let changed: () -> Void
  var body: some View {
    if !book.entries.isEmpty {
      HStack {
        Picker(
          "Cuenta",
          selection: Binding(
            get: { book.selection },
            set: {
              book.selection = $0
              message = ""
            })
        ) {
          ForEach(book.entries) { entry in
            Text(entry.label).tag(Optional(entry.id))
          }
          Text("Añadir cuenta…").tag(nil as [String]?)
        }
        if let current = book.current {
          Toggle(
            "Mostrar en agenda",
            isOn: Binding(
              get: { current.visible },
              set: {
                book.show($0)
                changed()
              }))
          Button("Añadir cuenta") {
            book.selection = nil
            message = ""
          }
        }
      }
    }
  }
}

struct CalendarChoices: View {
  let choices: [(id: String, name: String, color: String?)]
  let selected: Set<String>
  let change: (Set<String>) -> Void
  var body: some View {
    Menu {
      ForEach(choices, id: \.id) { choice in
        Toggle(
          isOn: Binding(
            get: { selected.contains(choice.id) },
            set: { enabled in
              var ids = selected
              if enabled { ids.insert(choice.id) } else { ids.remove(choice.id) }
              if !ids.isEmpty { change(ids) }
            })
        ) {
          if let hex = choice.color, hex.hasPrefix("#"), hex.count == 7,
            let rgb = UInt32(hex.dropFirst(), radix: 16)
          {
            Circle().fill(
              Color(
                red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                blue: Double(rgb & 255) / 255)
            ).frame(width: 10, height: 10)
          }
          Text(choice.name)
        }.disabled(selected == [choice.id])
      }
    } label: {
      Text(
        selected.count == 1
          ? choices.first { selected.contains($0.id) }?.name ?? "Calendario"
          : "Calendarios · \(selected.count)")
    }
  }
}
