// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI

@MainActor final class GoogleSession: ObservableObject {
  @Published private(set) var snapshot: GoogleAgenda?
  @Published private(set) var busy = false
  @Published private(set) var message = ""
  @Published private(set) var includesTasks = false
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
      await load(state, token: token, tasks: tasks)
    } catch is CancellationError {
      message = "Autorización cancelada"
    } catch {
      message = error is Failure ? error.localizedDescription : "No se completó el inicio de sesión"
    }
  }
  private var client: GoogleClient?

  func disconnect(_ state: AgendaState) {
    snapshot = nil
    state.googleSource = nil
    client = nil
    message = ""
    includesTasks = false
  }

  func load(
    _ state: AgendaState, token: String? = nil, selection: String? = nil, tasks: Bool = false
  ) async {
    guard !smoke, !busy else { return }
    busy = true
    defer { busy = false }
    if let token {
      disconnect(state)
      client = GoogleClient(token: token)
      includesTasks = tasks
    }
    guard let client else { return }
    do {
      let value = try await client.read(
        previous: snapshot, selection: selection, tasks: includesTasks)
      snapshot = value
      state.googleSource = ReadOnlySource(value.dated, origin: "Google", updated: Date())
      message = ""
    } catch GoogleError.unauthorized {
      disconnect(state)
      message = "La sesión ha caducado o la cuenta ha cambiado. Conecta de nuevo."
    } catch GoogleError.denied {
      disconnect(state)
      message = "Acceso denegado. Revisa los permisos de lectura de Calendar y Tasks."
    } catch {
      if snapshot == nil { self.client = nil }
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
      snapshot = try await demo.read(tasks: true, now: Date(timeIntervalSince1970: 1_797_379_200))
      includesTasks = true
    }
  #endif
}

struct GooglePanel: View {
  @EnvironmentObject private var state: AgendaState
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var model: GoogleSession
  @LocalState private var token = ""
  @LocalState private var id = ""
  @LocalState private var secret = ""
  @LocalState private var manual = false
  @LocalState private var tasks = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Google Calendar y Tasks").font(.title2.bold())
      if let data = model.snapshot {
        HStack {
          Picker(
            "Calendario",
            selection: Binding(
              get: { data.calendar.id },
              set: { id in
                Task { await model.load(state, selection: id) }
              })
          ) {
            ForEach(data.calendars) { calendar in
              HStack {
                if let hex = calendar.backgroundColor, hex.hasPrefix("#"), hex.count == 7,
                  let rgb = UInt32(hex.dropFirst(), radix: 16)
                {
                  Circle().fill(
                    Color(
                      red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                      blue: Double(rgb & 255) / 255)
                  ).frame(width: 10, height: 10)
                }
                Text(calendar.name)
              }.tag(calendar.id)
            }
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
        Text("Solo lectura con calendar.readonly y, opcionalmente, tasks.readonly.")
        Picker("Acceso", selection: $manual) {
          Text("Navegador").tag(false)
          Text("Token temporal").tag(true)
        }.pickerStyle(.segmented)
        if manual {
          SecureField("Token OAuth de Google", text: $token)
        } else {
          TextField("ID del cliente OAuth de escritorio", text: $id)
          SecureField("Secreto del cliente de escritorio", text: $secret)
          Text(
            "Se abrirá el navegador y un puerto temporal en 127.0.0.1 para recibir la respuesta."
          ).font(.caption)
        }
        Toggle("Incluir todas las listas de Google Tasks", isOn: $tasks)
        Text(
          "Los datos y el token se mantienen en memoria hasta desconectar o salir. Las citas y las tareas con fecha aparecerán en tu agenda."
        ).foregroundStyle(.secondary)
        Button(manual ? "Conectar y leer" : "Iniciar sesión con Google") {
          let key = token
          let credential = secret
          let desktop = id
          let browser = !manual
          let include = tasks
          token = ""
          secret = ""
          id = ""
          Task {
            if browser {
              await model.authorize(state, id: desktop, secret: credential, tasks: include)
            } else {
              await model.load(state, token: key, tasks: include)
            }
          }
        }.disabled(manual ? token.isEmpty : id.isEmpty)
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
