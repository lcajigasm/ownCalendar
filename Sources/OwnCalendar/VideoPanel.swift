// SPDX-License-Identifier: MPL-2.0
import Domain
import Providers
import SwiftUI

struct VideoAccount: Codable, Identifiable {
  let id: UUID
  let name: String
  let provider: VideoProvider
}

@MainActor final class VideoAccounts: ObservableObject {
  static let shared = VideoAccounts()
  @Published private(set) var accounts: [VideoAccount] = []
  @Published private(set) var primary: UUID?
  let meetings = MeetingStore(
    file: URL.applicationSupportDirectory.appending(path: "ownCalendar/meetings.json"))
  private init() {
    guard !smoke else { return }
    if let data = UserDefaults.standard.data(forKey: "videoAccounts") {
      accounts = (try? JSONDecoder().decode([VideoAccount].self, from: data)) ?? []
    }
    primary = UserDefaults.standard.string(forKey: "videoPrimary").flatMap(UUID.init(uuidString:))
  }
  func choose(_ id: UUID?) {
    primary = id
    UserDefaults.standard.set(id?.uuidString, forKey: "videoPrimary")
  }
  func save(_ account: VideoAccount, token: String) throws {
    guard !smoke, !account.name.isEmpty, !token.isEmpty, !token.contains(where: { $0.isWhitespace })
    else {
      throw Failure("Indica nombre y token")
    }
    let secret = Secret(url: account.provider.base, user: account.name, password: token)
    if accounts.contains(where: { $0.id == account.id }) {
      try secret.replace(account.id)
    } else {
      try secret.store(account.id)
      accounts.append(account)
    }
    UserDefaults.standard.set(try JSONEncoder().encode(accounts), forKey: "videoAccounts")
    if primary == nil { choose(account.id) }
  }
  func disconnect(_ id: UUID, referenced: Bool) async throws {
    let inUse = try await meetings.records().values.contains { $0.account == id }
    try Secret.remove(id)
    guard !inUse && !referenced else { return }
    accounts.removeAll { $0.id == id }
    UserDefaults.standard.set(try JSONEncoder().encode(accounts), forKey: "videoAccounts")
    if primary == id { choose(accounts.first?.id) }
  }
}

extension Item {
  @MainActor func copyForEditor() async throws -> Item {
    if smoke { return independentCopy(room: nil) }
    return independentCopy(room: try await VideoAccounts.shared.meetings.records()[id])
  }
}

struct VideoPanel: View {
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var state: AgendaState
  @ObservedObject private var registry = VideoAccounts.shared
  @Binding var row: Item
  @LocalState private var provider = VideoProvider.zoom
  @LocalState private var token = ""
  @LocalState private var name = ""
  @LocalState private var status = ""
  @LocalState private var remoteID = ""
  @LocalState private var current: VideoMeeting?
  @LocalState private var busy = false
  @LocalState private var confirmCancel = false
  @LocalState private var forget = false
  @LocalState private var disconnect = false
  @LocalState private var recover = false
  private var saved: Bool {
    state.agenda.items.contains {
      $0.id == row.id && $0.title == row.title && $0.meetingTitle == row.meetingTitle
        && $0.start == row.start && $0.end == row.end
        && $0.remote == nil && $0.identity == nil && !$0.allDay && !$0.task && $0.frequency == .once
    }
  }
  private var account: VideoAccount? {
    registry.accounts.first {
      $0.id == (current?.account ?? row.local.videoAccount ?? registry.primary)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Videollamadas").font(.title2.bold())
      Text(
        "Usa un token de acceso OAuth de tu cuenta. Se guarda en el Llavero de este Mac. Al crear o actualizar se envían el título de la sala y el horario, sin invitados. Meet crea un evento en el calendario principal de Google."
      )
      HStack {
        Picker("Proveedor", selection: $provider) {
          ForEach(VideoProvider.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        TextField("Nombre de cuenta", text: $name)
      }
      HStack {
        SecureField("Token OAuth", text: $token)
        Button("Añadir cuenta") {
          let new = VideoAccount(id: UUID(), name: name, provider: provider)
          do {
            try registry.save(new, token: token)
            if current == nil { row.local.videoAccount = new.id }
            token = ""
            name = ""
            status = ""
          } catch { status = error.localizedDescription }
        }.disabled(token.isEmpty || name.isEmpty)
      }
      Divider()
      Picker(
        "Cuenta de la cita o plantilla",
        selection: Binding(
          get: { current?.account ?? row.local.videoAccount },
          set: { row.local.videoAccount = $0 })
      ) {
        Text("Predeterminada").tag(nil as UUID?)
        ForEach(registry.accounts) { entry in
          Text(entry.provider.rawValue + " · " + entry.name).tag(Optional(entry.id))
        }
      }.disabled(current != nil)
      TextField(
        "Título de la sala (opcional)",
        text: Binding(
          get: { row.local.videoTitle ?? "" },
          set: { row.local.videoTitle = $0.isEmpty ? nil : $0 })
      )
      .disabled(current != nil && current?.remoteID == nil)
      Text("Título que recibirá el proveedor · " + row.meetingTitle).font(.callout).lineLimit(2)
      if let account {
        Text(account.provider.rawValue + " · " + account.name)
        HStack {
          Button("Predeterminada") { registry.choose(account.id) }.disabled(
            registry.primary == account.id)
          Button("Renovar token") {
            do {
              try registry.save(account, token: token)
              token = ""
              status = "Token actualizado"
            } catch { status = error.localizedDescription }
          }.disabled(token.isEmpty)
          Button("Desconectar") { disconnect = true }
        }
        if !saved {
          Text(
            "Para crear o actualizar una sala, guarda primero una cita local individual con horario y vuelve a abrirla."
          )
        }
        if current == nil {
          Button("Crear sala y obtener enlace") { perform(.create, account) }.disabled(!saved)
        } else if current?.remoteID == nil {
          Text("Alta sin confirmar. Comprueba el proveedor antes de volver a crear una sala.")
          if account.provider == .zoom || account.provider == .webex {
            TextField("ID de la reunión creada", text: $remoteID)
            Button("Recuperar enlace por ID") { recover = true }.disabled(
              remoteID.isEmpty)
          } else {
            Button("Recuperar con el mismo identificador") { perform(.create, account) }
          }
          Button("Descartar intento sin sala") { forget = true }
        } else {
          HStack {
            Button("Consultar enlace") { perform(.retrieve, account) }
            Button("Actualizar título y horario") { perform(.update, account) }.disabled(!saved)
            Button("Cancelar sala…", role: .destructive) { confirmCancel = true }
          }
        }
      }
      if let link = current?.link {
        Text(link).textSelection(.enabled).lineLimit(2)
        Button("Usar enlace en el editor") { row.conference = link }
      }
      Text(
        "Guarda la cita para conservar el enlace. Cerrar el editor o eliminar una cita local no cancela una sala remota. Para un enlace fijo, rellena Conferencia y guarda la plantilla."
      ).font(.callout)
      if !status.isEmpty { Text(status).textSelection(.enabled) }
      HStack {
        if busy { ProgressView().controlSize(.small) }
        Spacer()
        Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
    }.padding(24).frame(width: 580).disabled(busy).interactiveDismissDisabled(busy)
      .task { await load() }
      .confirmationDialog(
        "¿Vincular la reunión \(remoteID) a esta cita? Podrás modificarla y cancelarla.",
        isPresented: $recover
      ) { Button("Vincular") { if let account { perform(.retrieve, account) } } }
      .confirmationDialog(
        "¿Cancelar la sala remota? En Meet se elimina el evento de Google asociado.",
        isPresented: $confirmCancel
      ) {
        Button("Cancelar sala", role: .destructive) { if let account { perform(.cancel, account) } }
      }
      .confirmationDialog(
        "Comprueba que no existe ninguna sala. Volver a crearla podría duplicarla.",
        isPresented: $forget
      ) {
        Button("Confirmo que no existe", role: .destructive) {
          Task {
            do {
              try await registry.meetings.forgetPending(row.id)
              await load()
            } catch { status = error.localizedDescription }
          }
        }
      }
      .confirmationDialog(
        "¿Eliminar el token del Llavero? Las salas existentes seguirán activas.",
        isPresented: $disconnect
      ) {
        Button("Desconectar", role: .destructive) {
          guard let account else { return }
          do {
            busy = true
            Task {
              defer { busy = false }
              do {
                let referenced = (state.agenda.items + state.agenda.templates).contains {
                  $0.local.videoAccount == account.id
                }
                try await registry.disconnect(account.id, referenced: referenced)
                if !registry.accounts.contains(where: { $0.id == account.id }) {
                  row.local.videoAccount = nil
                }
                status = "Token eliminado"
              } catch { status = error.localizedDescription }
            }
          }
        }
      }
  }
  private func load() async {
    guard !smoke else { return }
    do { current = try await registry.meetings.records()[row.id] } catch {
      status = "No se pudo leer el registro de salas"
    }
  }
  private func perform(_ action: VideoAction, _ account: VideoAccount) {
    guard !busy, !smoke else { return }
    busy = true
    Task {
      defer { busy = false }
      do {
        let saved = try Secret.read(account.id)
        guard saved.url == account.provider.base else { throw Failure("Cuenta incompatible") }
        let result = try await registry.meetings.perform(
          action, item: row, account: account.id,
          provider: account.provider, token: saved.password, recoveryID: remoteID)
        if let link = result?.link {
          row.conference = link
        } else if action == .cancel && row.conference == current?.link {
          row.conference = nil
        }
        current = result
        status =
          action == .cancel
          ? "Sala cancelada"
          : result?.link == nil
            ? "Enlace pendiente. Vuelve a consultar." : "Enlace disponible en el editor"
      } catch {
        status =
          error is Failure
          ? error.localizedDescription : "Respuesta no confirmada. Revisa el proveedor."
        await load()
      }
    }
  }
}
